# Base de las policies del catálogo: solo owner y admin lo ven y lo gestionan.
class CatalogPolicy < ApplicationPolicy
  def index? = member_at_least?(:admin)
  def create? = manage?
  def update? = manage?
  def destroy? = manage?

  private
    def manage?
      member_at_least?(:admin) && record.organization_id == membership.organization_id
    end
end
