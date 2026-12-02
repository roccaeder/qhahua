module Identity
  # La raíz: lleva a cada persona a su empresa por defecto.
  # Sin empresas muestra un aviso.
  class HomeController < ApplicationController
    skip_authorization # todavía no hay empresa en contexto; solo mira las membresías propias

    def show
      membership = default_membership
      redirect_to organization_path(membership.organization) if membership
    end

    private
      # La última empresa usada si sigue siendo miembro; si no, la primera por nombre.
      def default_membership
        memberships = Current.user.memberships.by_organization_name.to_a
        last_used_id = cookies.signed[OrganizationContext::LAST_ORGANIZATION_COOKIE]

        memberships.find { |membership| membership.organization_id == last_used_id } || memberships.first
      end
  end
end
