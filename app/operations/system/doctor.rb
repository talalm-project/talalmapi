module System
  class Doctor
    def execute!
      db = ActiveRecord::Base.connection_db_config.configuration_hash
      { app: { name: "talalmapi", env: Rails.env, api_prefix: ENV.fetch("API_PREFIX", "") },
        database: db.slice(:host, :port, :database).merge(configured: true, driver: db[:adapter]),
        storage: { max_content_length_mb: Upload.limit / 1.megabyte, s3: {
          bucket: Storage.bucket, region: ENV.fetch("STORAGE_S3_REGION", "us-east-1"),
          endpoint: ENV["STORAGE_S3_ENDPOINT"], addressing_style: "path",
          prefix: nil, public_url: ENV["STORAGE_S3_DOWNLOAD_ENDPOINT"], acl: nil, signature_version: "s3v4", create_bucket: true,
          session_token_configured: false, presigned_expires_in: ENV.fetch("STORAGE_S3_PRESIGNED_EXPIRES_IN", "3600").to_i,
          access_key_configured: ENV["STORAGE_S3_ACCESS_KEY_ID"].present?,
          secret_key_configured: ENV["STORAGE_S3_SECRET_ACCESS_KEY"].present?
        } }, model_settings: ModelSetting.current.payload }
    end
  end
end
