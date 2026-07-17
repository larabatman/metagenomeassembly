process FILTER_BINS_BY_SIZE {
    // Filters bins outside a configurable size range before downstream refinement.
    // Oversized bins (likely host-derived eukaryotic sequence) degrade refinement accuracy.
    // Undersized bins (too few genes for reliable annotation) cause Pyrodigal crashes in CheckM2.
    tag "$meta.id"
    // $meta.id: sample identifier used as SLURM job name and prefix in published output paths
    label 'process_low'

    input:
    // Inputs:
    // meta: map of sample metadata threaded through pipeline
    // bins: 1+ gzipped FASTA files produced by binners, collected into a single channel element
    tuple val(meta), path(bins)

    output:
    // filtered/*.gz: bins passing both size checks, symlinked into filtered/ for NF to stage them
    tuple val(meta), path("filtered/*.gz"), emit: filtered_bins, optional: true
    // excluded_bins.log: TSV recording every rejected bin with its actual size and reason
    path "excluded_bins.log",               emit: log

    script:
    // ?: use the user-supplied value if set, otherwise fall back to sensible defaults
    // min_size mirrors params.minimum_bin_size so the threshold is consistent with what
    // is passed to binners that support it natively (e.g. MetaBat2 --minClsSize)
    // max_size default of 20 Mb is a generous ceiling for typical prokaryotic MAGs
    def min_size = params.minimum_bin_size ?: 0
    def max_size = params.max_bin_size     ?: 20000000
    """
    mkdir -p filtered

    # Create an empty log for output declaration satisfaction, even if every bin passes
    touch excluded_bins.log

    # Iterate over every bin file staged into the work dir
    # Measure total sequence length by decompressing the .fa.gz without writing a temp file,
    # awk skips header lines (starting with >) and accumulates character count of each
    # sequence line, adding each line individually.
    # Print total base-pair count after all lines are processed.
    for bin in ${bins}; do
        total_bp=\$(zcat "\$bin" | awk '!/^>/{sum+=length(\$0)} END{print sum}')

        if [ "\$total_bp" -lt ${min_size} ]; then
            # Bin is below minimum size — too small for reliable gene calling in CheckM2.
            # -lt: strict less-than so a bin exactly at the threshold is kept.
            # Columns: actual size (bp) | reason | original filename
            echo -e "\${total_bp}\tBELOW_MIN_SIZE\t\$bin" >> excluded_bins.log

        elif [ "\$total_bp" -gt ${max_size} ]; then
            # Bin exceeds maximum size — likely host-derived eukaryotic sequence.
            # -gt: strict greater-than so a bin exactly at the threshold is kept.
            # Columns: actual size (bp) | reason | original filename
            echo -e "\${total_bp}\tABOVE_MAX_SIZE\t\$bin" >> excluded_bins.log

        else
            # Bin passes both checks — symlink into filtered/ for NF to stage downstream.
            # readlink -f resolves the full absolute path before symlinking, which is
            # necessary because Nextflow stages inputs as symlinks itself.
            ln -s \$(readlink -f "\$bin") filtered/\$(basename "\$bin")
        fi
    done
    """
}