// Define SEMIBIN2 process
process SEMIBIN2 {
    // Set display tag for this process run using sample ID from the meta map
    tag "$meta.id"
    // Assign resource label to process: NF config file maps labels to actual CPU/memory/time requests
    label 'process_medium'
    // Specifies a Conda env file located next to module when running with -profile conda
    conda "${moduleDir}/environment.yml"
    // Define container image to use when running with Apptainer
    // if container engine is singularity AND not pulling from Docker, use the Galaxy Singularity image, otherwise use the BioContainer Docker image
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/semibin:2.1.0--pyhdfd78af_0' :
        'biocontainers/semibin:2.1.0--pyhdfd78af_0' }"
    // INPUT BLOCK
    // Declares what the process expects to receive from a channel
    input:
    // Tuple of multiple items that travel together as sample:
    // -val(meta): dictionary map of metadata, with at least meta.id
    // -path(fasta): assembly FASTA file with contigs
    // -path(bam): alignement BAM file of reads mapped back to the contigs
    tuple val(meta), path(fasta), path(bam)

    // OUTPUT BLOCK
    // Declares what files/ values this process emits to downstream channels
    output:
    // Emits the metadata + any .fa.gz files produced in the "output_bins" directory
    // - optional: true allows files to NOT be produced, no error if empty. This is important because SemiBin2 requires <= 128 contigs to train its VAE. With this, it exits 0 but writes nothing.
    // - emit: fasta names this output channel to later use SEMIBIN2.out.fasta
    tuple val(meta), path("output_bins/*.fa.gz"), optional:true, emit: fasta
    // Emit the versions.yml file that records software versions 
    path "versions.yml"                                        , emit: versions

    // let params disable this process entirely without removing it from the workflow graph
    when:
    task.ext.when == null || task.ext.when

    script:
    // args: any extra CLI flags injected from conf/modules.config via axt.args., defaults to empty string so the command still works with no config override
    // prefix: used to namespace output filenames so bins from different samples do not collide in the results directory. 
    def args   = task.ext.args   ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    # single_easy_bin is the all-in-one mode that runs abundance estimation, model training and binning in one command
    # --sequening-type long_read: tunes internal thresholds for PacBio HiFi read characteristics 
    # -i: input contigs, metaMDBG assembly FASTA
    # -o: output dir name inside work dir
    # --self-supervised: train VAE on the sampel's own contigs rather than using a pre-built reference database
    # --threads: pass NF's allocated CPU count, avoids hard-coding and respects process_medium
    SemiBin2 single_easy_bin \\
        --sequencing-type long_read \\
        -i ${fasta} \\
        -b ${bam} \\
        -o semibin2_out \\
        --self-supervised \\
        --threads ${task.cpus} \\
        ${args}

    mkdir -p output_bins
    # SemiBin2 writes alreafy-gzipped .fa.gz files, not plain .fa
    # ls ... 1 >/dev/null 2>&1 pattern for existence check:
    # - stdout (1) is discarded as we only care about whether ls succeeds, not its output
    # - stderr (2) is also discarded, suppressing the "no such file" shell noise
    # if block runs only if at least one .fa.gz exists, which guards against a cp on an empty that exits itself non-zero and crash the task
    # doe .ga.gz extension, get the bin identifier and prepend the sample prefix so the final filename is unique across samples
    if ls semibin2_out/output_bins/*.fa.gz 1>/dev/null 2>&1; then
        for f in semibin2_out/output_bins/*.fa.gz; do
            bin_name=\$(basename "\${f}" .fa.gz)
            cp "\${f}" "output_bins/${prefix}.semibin2.\${bin_name}.fa.gz"
        done
    fi
    # Heredoc writes a YAML version record consumed by nf-core's version-tracking system, stripping "SemiBin2" prefix from --version output 
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        semibin2: \$( SemiBin2 --version 2>&1 | sed 's/SemiBin2 //' )
    END_VERSIONS
    """

    stub:
    // stub runs instead of script when -stub or -stub-run is passed to NF, to test the pipeline's channel wiring and publish results without actually running SemiBin2
    // create a minimal valid gzipped FASTA, so downstream path() declarations are satisfied and pipeline graph can be fully validated, cheaply
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    mkdir -p output_bins
    # create a calid but empty gzip stream, since zero-byte .gz would fail gzip integrity checks downstream, but piping an empty string produces a structurally valid archive
    echo "" | gzip > output_bins/${prefix}.semibin2.bin_0.fa.gz

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        semibin2: \$( SemiBin2 --version 2>&1 | sed 's/SemiBin2 //' )
    END_VERSIONS
    """
}
