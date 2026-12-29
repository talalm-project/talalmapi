require "tmpdir"
require "timeout"

module Papers
  class Compile
    FLAGS = { "pdflatex" => "-pdf", "xelatex" => "-xelatex", "lualatex" => "-lualatex" }.freeze

    def self.enqueue(paper)
      ApiError.invalid(:files) unless paper.paper_files.exists?
      compiler = paper.data["compiler"]
      compiler = "pdflatex" unless FLAGS.key?(compiler)
      paper.compile_jobs.create!(status: "pending", builder: "latexmk", compiler: compiler,
        main_file: paper.data.fetch("main_file", "main.tex").delete_prefix("source/"))
    end

    def self.run_once
      ActiveRecord::Base.connection_pool.with_connection do |connection|
        CompileJob.where(status: %w[pending running]).order(:created_at).pluck(:id).each do |id|
          lock = Digest::SHA256.digest(id).unpack1("q>")
          next unless connection.select_value("SELECT pg_try_advisory_lock(#{lock})")
          begin
            job = CompileJob.find_by(id: id, status: %w[pending running])
            next unless job
            new(job).execute!
            return true
          ensure
            connection.execute("SELECT pg_advisory_unlock(#{lock})")
          end
        end
      end
      false
    end

    def initialize(job)
      @job, @paper = job, job.paper
    end

    def execute!
      @job.update!(status: "running", started_at: Time.current)
      Dir.mktmpdir("paper-") do |dir|
        @paper.paper_files.each do |file|
          path = File.join(dir, relative(file.path.delete_prefix("source/")))
          FileUtils.mkdir_p(File.dirname(path))
          File.binwrite(path, Storage.read(file.storage_key))
        end
        main = relative(@job.main_file)
        return fail_job("Main file not found: #{main}") unless File.file?(File.join(dir, main))
        ok = run(dir, main)
        logs = File.binread(File.join(dir, ".compile.log"), 200_000).to_s.force_encoding("UTF-8").scrub.delete("\0")
        prefix = "papers/#{@paper.id}/build/#{@job.id}"
        pdf = File.join(dir, "build", "#{File.basename(main, '.*')}.pdf")
        @job.log_key = "#{prefix}/compile.log"
        Storage.write(@job.log_key, logs, "text/plain")
        return fail_job("LaTeX compilation failed.", logs) unless ok && File.file?(pdf)
        key = "#{prefix}/output.pdf"
        Storage.write(key, File.binread(pdf), "application/pdf")
        @paper.with_lock do
          @job.update!(status: "success", logs: logs, output_pdf_key: key, finished_at: Time.current)
          @paper.update!(data: @paper.data.merge(latest_compile_job_id: @job.id, latest_pdf_key: key))
        end
      end
    rescue Timeout::Error
      fail_job("Compilation timed out.")
    rescue StandardError => error
      fail_job("Compilation failed: #{error.class}")
    end

    private

    def relative(path)
      raise ArgumentError if path.start_with?("-", "/") || path.split("/").intersect?(["..", ".", ""])
      path
    end

    def run(dir, main)
      env = { "PATH" => ENV.fetch("PATH"), "HOME" => dir, "openin_any" => "p", "openout_any" => "p" }
      pid = Process.spawn(env, "latexmk", "-norc", FLAGS.fetch(@job.compiler), "-no-shell-escape",
        "-interaction=nonstopmode", "-halt-on-error", "-outdir=build", main, chdir: dir, unsetenv_others: true,
        pgroup: true, out: File.join(dir, ".compile.log"), err: [:child, :out])
      Timeout.timeout(ENV.fetch("LATEX_TIMEOUT_SECONDS", "120").to_i) { Process.wait2(pid).last.success? }
    rescue Timeout::Error
      Process.kill("KILL", -pid)
      Process.wait(pid)
      raise
    end

    def fail_job(message, logs = message)
      @job.update!(status: "failed", error_message: message, logs: logs, finished_at: Time.current)
    end
  end
end
