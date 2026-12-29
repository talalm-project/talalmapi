module Storage
  module_function

  def bucket
    ENV.fetch("STORAGE_S3_BUCKET", "talalmapi-rails-#{Rails.env}")
  end

  def client
    @client ||= build_client(ENV.fetch("STORAGE_S3_ENDPOINT", "http://localhost:9000"))
  end

  def build_client(endpoint)
    Aws::S3::Client.new(
      endpoint: endpoint,
      region: ENV.fetch("STORAGE_S3_REGION", "us-east-1"), force_path_style: true,
      access_key_id: ENV.fetch("STORAGE_S3_ACCESS_KEY_ID"),
      secret_access_key: ENV.fetch("STORAGE_S3_SECRET_ACCESS_KEY"),
      http_open_timeout: 5, http_read_timeout: 60
    )
  end

  def ensure_bucket
    client.head_bucket(bucket: bucket)
  rescue Aws::S3::Errors::NotFound, Aws::S3::Errors::NoSuchBucket
    client.create_bucket(bucket: bucket)
  end

  def write(key, data, type)
    client.put_object(bucket: bucket, key: key, body: data, content_type: type)
  end

  def read(key)
    client.get_object(bucket: bucket, key: key).body.read
  end

  def delete(key)
    client.delete_object(bucket: bucket, key: key)
  end

  def url(key)
    # Sign the browser hostname because the S3 signature includes the host.
    endpoint = ENV.fetch("STORAGE_S3_DOWNLOAD_ENDPOINT", nil)
    signer = endpoint.present? ? build_client(endpoint) : client
    Aws::S3::Presigner.new(client: signer).presigned_url(:get_object, bucket: bucket, key: key,
      expires_in: ENV.fetch("STORAGE_S3_PRESIGNED_EXPIRES_IN", "3600").to_i)
  end
end
