require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Qhahua
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    # rubocop: los cops propios solo los carga RuboCop (no hay rubocop en producción).
    config.autoload_lib(ignore: %w[assets tasks rubocop])

    # app/shared (Result, EventBus, Money…) se carga una sola vez y no se recarga en
    # desarrollo: así se puede usar desde los initializers (event_subscriptions.rb) y
    # las suscripciones no se duplican al recargar. Por la misma razón, Shared no puede
    # depender de clases recargables del resto de la app (CLAUDE.md §2).
    # Si cambias algo en app/shared, reinicia bin/dev.
    config.autoload_once_paths << "#{root}/app/shared"

    # La interfaz va en español. rails-i18n trae los mensajes estándar de Rails
    # (validaciones, fechas, números) y solo carga los idiomas de esta lista.
    config.i18n.available_locales = [ :es ]
    config.i18n.default_locale = :es

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
