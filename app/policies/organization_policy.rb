class OrganizationPolicy < ApplicationPolicy
  def show? = own_organization? && member_at_least?(:viewer)
  def update? = own_organization? && member_at_least?(:admin)
  def destroy? = own_organization? && member_at_least?(:owner)

  private
    # Un miembro nunca actúa sobre una empresa distinta de la suya.
    def own_organization?
      membership.present? && record.id == membership.organization_id
    end
end
