namespace :system do
  desc "Fill missing local model settings and probe the embedding server"
  task configure_local_llm: :environment do
    admin = User.active.find_by(role: "admin", email: ENV.fetch("ADMIN_EMAIL", "admin@example.com"))
    abort "Set ADMIN_EMAIL to an existing active administrator." unless admin
    result = ModelSettings::ConfigureLocalLlm.new(admin).execute!
    puts result ? "Saved missing model settings." : "Both models already configured."
  rescue ApiError => error
    abort error.payload.to_json
  end

  desc "Process pending notebook files and paper compilation jobs"
  task start_notebook_worker: :environment do
    stopping = false
    %w[TERM INT].each { |signal| Signal.trap(signal) { stopping = true } }
    until stopping
      worked = Rails.application.executor.wrap do
        indexed = Notebooks::Worker.new.run_once
        compiled = Papers::Compile.run_once
        indexed || compiled
      end
      sleep 2 unless worked || stopping
    end
  end

  desc "Print sanitized diagnostics"
  task doctor: :environment do
    puts JSON.pretty_generate(System::Doctor.new.execute!)
  end

  desc "Back up the Rails database and dedicated bucket to a private directory"
  task create_backup: :environment do
    db = ActiveRecord::Base.connection_db_config.configuration_hash
    dir = Pathname.new(ENV.fetch("BACKUP_DIR", "storage/backups")).join(Time.now.utc.strftime("%Y%m%dT%H%M%SZ"))
    FileUtils.mkdir_p(dir.dirname)
    Dir.mkdir(dir, 0700)
    env = { "PGUSER" => db[:username], "PGPASSWORD" => db[:password], "PGHOST" => db[:host], "PGPORT" => db[:port].to_s }
    system(env, "pg_dump", "-Fc", "-f", dir.join("database.dump").to_s, db.fetch(:database), exception: true)
    manifest = {}
    Storage.client.list_objects_v2(bucket: Storage.bucket).each_page do |page|
      page.contents.each do |obj|
        name = Digest::SHA256.hexdigest(obj.key)
        manifest[name] = obj.key
        Storage.client.get_object(bucket: Storage.bucket, key: obj.key, response_target: dir.join(name).to_s)
      end
    end
    dir.join("objects.json").write(JSON.pretty_generate(manifest))
    puts "Backup complete in #{dir}. Keep SECRET_KEY_BASE separately."
  end

  desc "Clear the dedicated Rails database and bucket and reseed"
  task restore_factory_settings: :environment do
    db = ActiveRecord::Base.connection_db_config.database
    abort "Set CONFIRM_RESET=#{db}/#{Storage.bucket}" unless ENV["CONFIRM_RESET"] == "#{db}/#{Storage.bucket}"
    abort "Refusing to reset an unrelated database" unless db.start_with?("talalmapi_rails_") && Storage.bucket.start_with?("talalmapi-rails-")
    Storage.client.list_objects_v2(bucket: Storage.bucket).each_page do |page|
      page.contents.each { |obj| Storage.delete(obj.key) }
    end
    ActiveRecord::Base.connection_pool.with_connection do |connection|
      connection.execute("TRUNCATE users, notebooks, notebook_files, notebook_vectors, notebook_notes, model_settings, embedding_configs, papers, paper_files, compile_jobs")
    end
    Rails.application.load_seed
  end
end

namespace :services do
  desc "Create the dedicated S3 bucket"
  task create_bucket: :environment do
    Storage.ensure_bucket
  end
end

namespace :users do
  desc "Create the default administrator outside production"
  task create_default_admin: :environment do
    abort "Use users:create_admin in production" if Rails.env.production?

    email = "admin@example.com"
    if User.exists?(email: email)
      puts "Skipping #{email} because the account already exists."
      next
    end

    cmd = Users::Save.new(
      first_name: "admin",
      last_name: "example",
      email: email,
      role: "admin",
      password: "password",
      password_confirmation: "password"
    )
    cmd.execute!
    abort cmd.payload.to_json unless cmd.valid?

    puts "Created administrator #{email}."
  end

  desc "Create an administrator with ADMIN_EMAIL and ADMIN_PASSWORD"
  task create_admin: :environment do
    abort "Set ADMIN_EMAIL and ADMIN_PASSWORD" if ENV["ADMIN_EMAIL"].blank? || ENV["ADMIN_PASSWORD"].blank?
    abort "User already exists" if User.exists?(email: ENV["ADMIN_EMAIL"])
    Rails.application.load_seed
  end
end
