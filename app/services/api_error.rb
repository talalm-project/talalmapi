class ApiError < StandardError
  attr_reader :payload, :status

  def initialize(payload, status = 422)
    @payload = payload
    @status = status
    super(payload.to_s)
  end

  def self.invalid(field, message = "required")
    raise new({ field => [message] })
  end
end
