class Provider
  def initialize(config, key)
    raise ApiError.new({ model_settings: ["Configure this endpoint in Settings."] }, 503) unless config
    @config, @key = config, key
  end

  def post(params)
    response = Faraday.post(@config.fetch("endpoint")) do |request|
      request.options.open_timeout = 5
      request.options.timeout = 120
      request.headers["Authorization"] = "Bearer #{@key}" if @key.present?
      request.headers["Content-Type"] = "application/json"
      request.body = JSON.generate(params.merge(model: @config.fetch("model")))
    end
    provider_error!(response) unless response.success?
    data = JSON.parse(response.body)
    invalid_response! unless data.is_a?(Hash)
    data
  rescue JSON::ParserError
    invalid_response!
  rescue Faraday::TimeoutError
    raise ApiError.new({ message: "Provider timed out." }, 504)
  rescue Faraday::Error, SocketError => error
    raise ApiError.new({ message: "Provider timed out." }, 504) if error.cause.is_a?(Timeout::Error)
    raise ApiError.new({ message: "Provider unavailable." }, 502)
  end

  private

  def provider_error!(response)
    raise ApiError.new({ message: "Provider returned HTTP #{response.status}." }, 502)
  end

  def invalid_response!
    raise ApiError.new({ message: "Invalid provider response." }, 502)
  end
end
