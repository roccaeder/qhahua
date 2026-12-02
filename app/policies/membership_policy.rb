# Quién puede gestionar miembros. El recurso es la membresía sobre la que se actúa;
# en update? ya trae el rol nuevo, y el rol anterior sigue en role_in_database.
class MembershipPolicy < ApplicationPolicy
  def index? = member_at_least?(:admin)
  def create? = manage?
  def update? = manage?
  def destroy? = manage?

  private
    def manage?
      member_at_least?(:admin) && same_organization? && (membership.owner? || !involves_owner?)
    end

    def same_organization?
      record.organization_id == membership.organization_id
    end

    # Un admin no puede dar el rol owner ni tocar a quien ya lo tiene.
    def involves_owner?
      record.owner? || record.role_in_database == "owner"
    end
end
