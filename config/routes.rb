Rails.application.routes.draw do
  resource :session
  resources :passwords, param: :token
  resources :invitations, only: %i[ edit update ], param: :token, module: :identity
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Toda ruta de negocio vive bajo /o/:slug (la empresa va en la URL).
  scope "/o/:slug", module: :identity do
    get "/", to: "organizations#show", as: :organization
    resources :members, only: %i[ index create update destroy ]
  end

  scope "/o/:slug", module: :catalog do
    get "catalog", to: "taxonomies#show", as: :catalog
    resources :categories, only: %i[ create update destroy ]
    resources :subcategories, only: %i[ create update destroy ]
    resources :product_families, only: %i[ create update destroy ]
  end

  # Tras el login: redirige a la empresa por defecto del usuario.
  root "identity/home#show"
end
