# Base de las policies: responde "¿puede este miembro hacer esto con este recurso?".
# Niega todo por defecto; cada policy abre solo lo que su recurso permite.
#
# Matriz de permisos (decisión D7):
#
#   Acción                                   owner  admin  analyst  viewer
#   Ver datos, gráficos y descargar            ✅     ✅      ✅       ✅
#   Subir Excel y revisar ítems                ✅     ✅      ✅       —
#   Gestionar catálogo y reglas                ✅     ✅      —        —
#   Invitar, cambiar rol y quitar miembros     ✅     ✅*     —        —
#   Cambiar dueños y borrar la empresa         ✅     —       —        —
#
#   * Un admin no puede dar ni quitar el rol owner.
class ApplicationPolicy
  attr_reader :membership, :record

  def initialize(membership, record = nil)
    @membership = membership
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def update? = false
  def destroy? = false

  private
    def member_at_least?(role)
      membership.present? && membership.at_least?(role)
    end
end
