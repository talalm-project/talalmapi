class Inference < Provider
  def initialize(settings)
    super(settings.generation, settings.generation_key)
  end

  def self.messages(input)
    text = input["prompt"].presence || input["input"]
    messages = text.is_a?(Array) ? text : [{ "role" => "user", "content" => text }]
    unless messages.present? && messages.all? { |m| m.is_a?(Hash) && %w[user assistant system developer].include?(m["role"]) && m["content"].is_a?(String) && m["content"].present? }
      ApiError.invalid(:prompt, "A nonempty prompt or message list is required.")
    end
    messages
  end

  def call(messages, options = {}, system: nil)
    unless options.is_a?(Hash) && !options["stream"] && !options.keys.intersect?(%w[model model_id model_path connector_id messages endpoint api_key])
      ApiError.invalid(:options, "Model overrides and streaming are not supported.")
    end
    if system.present? && messages.none? { |m| %w[system developer].include?(m["role"]) }
      messages = [{ role: "system", content: system }, *messages]
    end
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    result = request do |context, model|
      chat = context.chat(**model)
      params = { "max_tokens" => @config["default_output_tokens"] }.merge(options)
      # Preserve the original wire roles (including developer) and message metadata.
      chat.with_provider_options(params.merge(messages: messages)).generate.raw.body
    end
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    choices = result["choices"]
    invalid_response! unless choices.is_a?(Array) && choices.first.is_a?(Hash) &&
      choices.first["message"].is_a?(Hash) && choices.first["message"]["content"].is_a?(String) &&
      choices.first["message"]["content"].present?
    usage = result["usage"] || {}
    invalid_response! unless usage.is_a?(Hash)
    prompt = usage["prompt_tokens"] || usage["input_tokens"]
    completion = usage["completion_tokens"] || usage["output_tokens"]
    invalid_response! unless [prompt, completion].compact.all?(Integer)
    { response: result, details: { prompt_tokens: prompt, completion_tokens: completion,
      total_tokens: usage["total_tokens"] || (prompt && completion && prompt + completion),
      elapsed_seconds: elapsed, finish_reason: choices.first["finish_reason"],
      tokens_per_second: completion && completion / elapsed } }
  end
end
