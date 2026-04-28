process LORBIN {
    tag "$meta.id"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    // NOTE: unlike SemiBin2, LorBin has no bioconda package. There is no environment.yml in this module directory, such that running -profile conda instead of -profile singulariy will fail this directive at runtime. 
    // The container below is the only supported execution path, a custom Docker image built manually and pushed to Docker Hub
    // Container selection logic:
    // - Singulatiry without Docker pull needs prefix with docker:// so Apptainer/ Singularity knows to pull from Docker Hub and convert to a .sif image on the fly. 
    // Different from SemiBin2, where a pre-built .sif existed on the Galaxy's depot
    // - All other engines use the Docker Hub image directly 
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'docker://larabatman/lorbin:0.1.0' :
        'larabatman/lorbin:0.1.0' }"

    input:
    tuple val(meta), path(fasta), path(bam)
    
    // Same optional: true as SemiBin, as LorBin requires <= 128 contigs for its DBSCAN/BIRCH clustering
    output:
    tuple val(meta), path("output_bins/*.fa.gz"), optional:true, emit: fasta
    path "versions.yml"                                        , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args   ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # LorBin bin: main binning subcommand
    # -fa: input contigs FASTA
    # -b: sorted BAM for coverage depth estimation
    # -o: output directory
    # --num_process: flag for thread count
    LorBin bin \
        -fa ${fasta} \
        -b ${bam} \
        -o lorbin_out \
        --num_process ${task.cpus} \
        ${args}

    mkdir -p output_bins
    # LorBin output format is version-dependent, were early releases wrote plain .fa and later ones .fa.gz. 
    # Two-branch check to handle both so the module does not break if the contained image is updated
    # Branch 1: uncompressed .fa files 
    # Copy each bin with the sample prefix, then gzip the whole output_bins/ dir in one pass
    # Branch 2: alread-gzipped .fa.gz files
    # Copy with prefix, no extra compression
    if ls lorbin_out/output_bins/*.fa 1>/dev/null 2>&1; then
        for f in lorbin_out/output_bins/*.fa; do
            bin_name=\$(basename "\${f}" .fa)
            cp "\${f}" "output_bins/${prefix}.lorbin.\${bin_name}.fa"
        done
        gzip output_bins/*.fa
    elif ls lorbin_out/output_bins/*.fa.gz 1>/dev/null 2>&1; then
        for f in lorbin_out/output_bins/*.fa.gz; do
            bin_name=\$(basename "\${f}" .fa.gz)
            cp "\${f}" "output_bins/${prefix}.lorbin.\${bin_name}.fa.gz"
        done
    fi

    # LorBin has no --version flag, so hard-coded to match the Docker image tag (larabatman/lorbin:0.1.0)
    # If the image is ever rebuilt with a newer LorBin commit, this string must be updated manually to keep the versions.yml accurate
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        lorbin: "0.1.0"
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p output_bins
    echo "" | gzip > output_bins/${prefix}.lorbin.bin_0.fa.gz

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        lorbin: "0.1.0"
    END_VERSIONS
    """
}
