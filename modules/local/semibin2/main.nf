process SEMIBIN2 {
    tag "$meta.id"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/semibin:2.1.0--pyhdfd78af_0' :
        'biocontainers/semibin:2.1.0--pyhdfd78af_0' }"

    input:
    tuple val(meta), path(fasta), path(bam)

    output:
    tuple val(meta), path("output_bins/*.fa.gz"), optional:true, emit: fasta
    path "versions.yml"                                        , emit: versions

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args   ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    SemiBin2 single_easy_bin \\
        --sequencing-type long_read \\
        -i ${fasta} \\
        -b ${bam} \\
        -o semibin2_out \\
        --self-supervised \\
        --threads ${task.cpus} \\
        ${args}

    mkdir -p output_bins
    if ls semibin2_out/output_bins/*.fa.gz 1>/dev/null 2>&1; then
        for f in semibin2_out/output_bins/*.fa.gz; do
            bin_name=\$(basename "\${f}" .fa.gz)
            cp "\${f}" "output_bins/${prefix}.semibin2.\${bin_name}.fa.gz"
        done
    fi

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        semibin2: \$( SemiBin2 --version 2>&1 | sed 's/SemiBin2 //' )
    END_VERSIONS
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p output_bins
    echo "" | gzip > output_bins/${prefix}.semibin2.bin_0.fa.gz

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        semibin2: \$( SemiBin2 --version 2>&1 | sed 's/SemiBin2 //' )
    END_VERSIONS
    """
}
