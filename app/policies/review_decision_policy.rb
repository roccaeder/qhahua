# Pantalla "Calidad y revisión": todos los miembros ven los grupos; deciden
# owner, admin y analyst (revisar es del analista, matriz en ApplicationPolicy).
class ReviewDecisionPolicy < ApplicationPolicy
  def index? = member_at_least?(:viewer)
  def show? = member_at_least?(:viewer)
  def create? = member_at_least?(:analyst)
  def revert? = create? && record.organization_id == membership.organization_id
end
