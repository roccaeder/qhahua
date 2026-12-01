# Los módulos se avisan hechos sin depender unos de otros.
#
#   EventBus.publish("ingestion.batch_completed", organization_id: 1, batch_id: 7)
#
#   # config/initializers/event_subscriptions.rb
#   EventBus.subscribe("ingestion.batch_completed") do |payload|
#     Analytics::RefreshRollupsJob.perform_later(payload[:organization_id])
#   end
#
# Reglas:
# - Nombre: "<modulo>.<hecho_en_pasado>", en minúsculas y con guiones bajos.
# - El payload siempre trae organization_id.
# - Los suscriptores reciben el payload congelado y solo encolan jobs: nunca hacen
#   el trabajo pesado dentro de la notificación.
# - Si un suscriptor falla, el error se reporta y los demás siguen.
module EventBus
  class InvalidEvent < ArgumentError; end

  NAME_FORMAT = /\A[a-z][a-z_]*\.[a-z][a-z_]*\z/
  REQUIRED_KEYS = %i[organization_id].freeze

  module_function

  def publish(name, payload)
    validate_name!(name)
    validate_payload!(name, payload)

    ActiveSupport::Notifications.instrument(name, payload.dup.freeze)
    nil
  end

  # Devuelve el suscriptor, para poder cancelarlo con EventBus.unsubscribe.
  def subscribe(name, &handler)
    validate_name!(name)
    raise ArgumentError, "subscribe needs a block" unless handler

    ActiveSupport::Notifications.subscribe(name) do |event|
      handler.call(event.payload)
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { event: name, payload: event.payload })
    end
  end

  def unsubscribe(subscriber)
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  def validate_name!(name)
    return if name.is_a?(String) && name.match?(NAME_FORMAT)

    raise InvalidEvent, "event name must look like 'module.past_event', got #{name.inspect}"
  end

  def validate_payload!(name, payload)
    raise InvalidEvent, "payload of #{name} must be a Hash" unless payload.is_a?(Hash)

    missing = REQUIRED_KEYS - payload.keys
    return if missing.empty?

    raise InvalidEvent, "payload of #{name} is missing #{missing.join(', ')}"
  end

  private_class_method :validate_name!, :validate_payload!
end
