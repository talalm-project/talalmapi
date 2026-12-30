Rails.application.routes.draw do
  scope ENV.fetch("API_PREFIX", "") do
    draw :system
    draw :registration
    draw :users
    get "health", to: "system#health"
    get "system/doctor", to: "workspace#doctor"
    get "dashboard", to: "workspace#dashboard"
    post "uploads", to: "workspace#upload"
    scope "system/model_settings", controller: :model_settings do
      get "/", action: :show
      put "/", action: :update
      post "infer", action: :infer
      post "embed", action: :embed
      post "generate_embeddings", action: :generate_embeddings
    end
    resources :notebooks, except: %i[new edit] do
      member do
        post :infer
        post :reindex
      end
      resources :notebook_notes, only: %i[index create destroy] do
        post :toggle_context, on: :member
      end
      resources :notebook_files, only: %i[index create destroy] do
        get :download, on: :member
      end
    end
    resources :papers, only: %i[index show create destroy] do
      member do
        post :latex_support_inference
        post :compile
        get "latest-pdf", action: :latest_pdf
      end
      resources :compile_jobs, path: "compile-jobs", only: %i[index show] do
        get :pdf, on: :member
      end
      delete "folders", to: "paper_files#destroy_folder"
      resources :paper_files, path: "files", only: %i[index show destroy] do
        post :upload, on: :collection
        get :content, on: :member
        put "content", on: :member, action: :update_content
      end
    end
  end
end
