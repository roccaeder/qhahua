# Deja la empresa de la URL (/o/:slug) en Current para toda la acción.
# Se busca solo entre las empresas del usuario: si no es miembro responde 404
# (y no 403) para no confirmar que esa empresa existe.
module OrganizationContext
  extend ActiveSupport::Concern

  # Recuerda en este navegador la última empresa usada. No da acceso a nada:
  # quien la lee comprueba que la persona siga siendo miembro.
  LAST_ORGANIZATION_COOKIE = :last_organization_id

  included do
    before_action :set_organization_context
  end

  private
    def set_organization_context
      membership = Current.user.memberships.joins(:organization)
        .includes(:organization).find_by!(organizations: { slug: params[:slug] })

      Current.membership = membership
      Current.organization = membership.organization
      remember_organization(membership.organization)
    end

    def remember_organization(organization)
      cookies.signed.permanent[LAST_ORGANIZATION_COOKIE] = { value: organization.id, httponly: true, same_site: :lax }
    end
end
