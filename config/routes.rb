Rails.application.routes.draw do
  # El endpoint de subida directa de Active Storage no pide sesión: cualquiera
  # podría llenar el bucket. Se apaga; las subidas las firma Ingestion por empresa.
  post "/rails/active_storage/direct_uploads", to: proc { [ 404, {}, [] ] }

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
    # Entrar a la empresa lleva a su pantalla de trabajo: la carga de archivos.
    # 302: es la pantalla de hoy, no una dirección definitiva que el navegador recuerde.
    get "/", to: redirect("/o/%{slug}/import_batches", status: 302), as: :organization
    resources :members, only: %i[ index create update destroy ]
  end

  scope "/o/:slug", module: :catalog do
    resources :categories, :subcategories, :product_families, :units,
      :materials, :brands, :classification_rules, except: :show
  end

  scope "/o/:slug", module: :ingestion do
    resources :import_batches, only: %i[ index create show ] do
      # Avance en vivo (Turbo Stream) mientras el worker procesa el lote.
      get :progress, on: :member
      resource :header_confirmation, only: :create
      resource :retry, only: :create
    end
    # Firma la subida directa a R2 (ver Ingestion::DirectUploadsController).
    resources :direct_uploads, only: :create
  end

  scope "/o/:slug", module: :records do
    resources :records, only: :index
  end

  scope "/o/:slug", module: :exports do
    # show: avance en vivo (Turbo Stream); download: valida y redirige al archivo.
    resources :exports, only: %i[ create show ], controller: :export_requests do
      get :download, on: :member
    end
  end

  # Un grupo se identifica por su nombre (?name=…): no tiene tabla propia.
  scope "/o/:slug/review", module: :review, as: :review do
    get "/", to: "groups#index", as: :groups
    get "/group", to: "groups#show", as: :group
    resources :decisions, only: :create do
      post :with_new_family, on: :collection, action: :create_with_new_family
      post :merge, on: :collection
      post :dismiss, on: :collection
      post :revert, on: :member
    end
    resources :rules, only: [ :new, :create ]
  end

  # Tras el login: redirige a la empresa por defecto del usuario.
  root "identity/home#show"
end
