# Lista completa de registros: todos los miembros la ven (ver datos y
# descargar es de todos los roles, matriz en ApplicationPolicy). Records es de
# solo lectura: no hay acciones para crear, cambiar ni borrar.
class RecordPolicy < ApplicationPolicy
  def index? = member_at_least?(:viewer)
end
