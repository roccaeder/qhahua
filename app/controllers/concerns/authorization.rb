# Los controladores preguntan a una policy antes de actuar:
#
#   authorize Current.organization, :update?
#
# En las vistas se usa allowed_to? para mostrar u ocultar botones.
# Toda acción debe autorizar o declarar skip_authorization; si se olvida,
# falla en desarrollo y en test (en producción no se interrumpe la petición).
module Authorization
  extend ActiveSupport::Concern

  class NotAuthorized < StandardError; end
  class MissingAuthorization < StandardError; end

  included do
    after_action :verify_authorized
    helper_method :allowed_to?
    rescue_from NotAuthorized, with: :render_forbidden
  end

  class_methods do
    def skip_authorization(**options)
      skip_after_action :verify_authorized, **options
    end
  end

  private
    def authorize(record, query)
      @authorization_performed = true
      raise NotAuthorized, "#{policy_for(record).class}##{query}" unless policy_for(record).public_send(query)

      record
    end

    def allowed_to?(record, query)
      policy_for(record).public_send(query)
    end

    def policy_for(record)
      policy_class = "#{record.model_name.name.demodulize}Policy".constantize
      policy_class.new(Current.membership, record)
    end

    def verify_authorized
      return if @authorization_performed || !Rails.env.local?

      raise MissingAuthorization, "#{self.class}##{action_name} no llamó a authorize ni a skip_authorization"
    end

    # Las peticiones de JavaScript (como la subida directa) reciben solo el código.
    def render_forbidden
      respond_to do |format|
        format.html { render "shared/forbidden", status: :forbidden }
        format.any { head :forbidden }
      end
    end
end
