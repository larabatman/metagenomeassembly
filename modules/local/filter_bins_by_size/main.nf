process FILTER_BINS_BY_SIZE {
    // Removes bins larger than a configurable size threshold before downstream refinement 
    // Oversized bins degrade refinement accuracy
    tag "$meta.id"
    // $meta.id: sample identifier used as SLURM job name and prefix in published output paths
    label 'process_low'

    input:
    // Inputs: 
    // meta: map of sample metadata threaded through pipeline
    // bins: 1+ gzipped FASTAL files produced by binners, collected into a single channel element
    tuple val(meta), path(bins)

    output:
    // fitered/*.gz: bins passing the size check, symlinked into filtered/ for NF to stage them
    tuple val(meta), path("filtered/*.gz"), emit: filtered_bins
    // excluded_bins.log: TSV recordeing every rejected bin with its actual size and reason
    path "excluded_bins.log",               emit: log

    script:
    // ?: use the user-supplied value if set, otherwise fallback to 20 Mb
    def max_size = params.max_bin_size ?: 20000000
    """
    mkdir -p filtered
    # Create an empty log for output declaration satisfaction, even if every bin passes
    touch excluded_bins.log
    # Iterate over every bin file staged into the work dir
    # Measure total sequence length by decompressing the .fa.gz without writing a temp file, awk to skip the header lines and accumulate character count of each sequence, adding each line individually
    # Print total base-pair count after all lines
    # Size gate: -le integer comparison such that a bin exactly at the threshold is kept. 
    # Bins exceeding threshold are logged, not kept 
    # Columns: actual size (bp) | reason | original path
    for bin in ${bins}; do
        total_bp=\$(zcat "\$bin" | awk '!/^>/{sum+=length(\$0)} END{print sum}')
        if [ "\$total_bp" -le ${max_size} ]; then
            ln -s \$(readlink -f "\$bin") filtered/\$(basename "\$bin")
        else
            echo -e "\${total_bp}\tSIZE_FILTER\t\$bin" >> excluded_bins.log
        fi
    done
    """
}
