module ModelSettings
  class ConfigureLocalLlm
    def initialize(admin, env: ENV)
      @admin, @env = admin, env
    end

    def execute!
      current = ModelSetting.current
      return if current.generation && current.embedding

      input = { "revision" => current.revision }
      unless current.generation
        input["generation"] = {
          "endpoint" => @env.fetch("LLM_INFERENCE_ENDPOINT", "http://127.0.0.1:8080/v1/chat/completions"),
          "model" => @env.fetch("LLM_INFERENCE_MODEL", "models/Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf")
        }
      end
      unless current.embedding
        input["embedding"] = {
          "endpoint" => @env.fetch("LLM_EMBEDDING_ENDPOINT", "http://127.0.0.1:8081/v1/embeddings"),
          "model" => @env.fetch("LLM_EMBEDDING_MODEL", "models/bge-small-f16.gguf")
        }
      end
      Save.new(@admin, input).execute!
    end
  end
end
