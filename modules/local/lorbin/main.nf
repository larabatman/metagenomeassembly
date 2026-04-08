process LORBIN {
    tag "$meta.id"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'docker://larabatman/lorbin:0.1.0' :
        'larabatman/lorbin:0.1.0' }"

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
    LorBin bin \
        -fa ${fasta} \
        -b ${bam} \
        -o lorbin_out \
        --num_process ${task.cpus} \
        ${args}

    mkdir -p output_bins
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
