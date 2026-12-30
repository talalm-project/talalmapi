# TalaLM stores complete URLs, including custom reverse-proxy paths, per service.
class TalaLlmProvider < RubyLLM::Provider
  class Protocol < RubyLLM::Protocols::ChatCompletions
    def completion_url = provider.api_base
    def embedding_url(...) = provider.api_base

    # Some compatible servers return JSON without a Content-Type header.
    def parse_completion_response(response)
      parse_json(response) { super }
    end

    def parse_embedding_response(response, **)
      parse_json(response) { super }
    end

    private

    def parse_json(response)
      response.env.body = JSON.parse(response.body) if response.body.is_a?(String)
      yield
    rescue TypeError, NoMethodError, ArgumentError, JSON::ParserError
      raise RubyLLM::Error.new("Invalid provider response", response: response)
    end
  end

  protocol :chat_completions, Protocol

  def self.configuration_options = %i[talalm_endpoint talalm_api_key]
  def self.configuration_requirements = %i[talalm_endpoint]
  def api_base = config.talalm_endpoint

  def headers
    config.talalm_api_key.present? ? { "Authorization" => "Bearer #{config.talalm_api_key}" } : {}
  end
end

RubyLLM::Provider.register :talalm, TalaLlmProvider
