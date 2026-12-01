# Deja la empresa de la URL (/o/:slug) en Current para toda la acción.
# Se busca solo entre las empresas del usuario: si no es miembro responde 404
# (y no 403) para no confirmar que esa empresa existe.
module OrganizationContext
  extend ActiveSupport::Concern

  included do
    before_action :set_organization_context
  end

  private
    def set_organization_context
      membership = Current.user.memberships.joins(:organization)
        .includes(:organization).find_by!(organizations: { slug: params[:slug] })

      Current.membership = membership
      Current.organization = membership.organization
    end
end
