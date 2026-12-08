# Lotes de importación: todos los miembros los ven; subir un Excel es de
# owner, admin y analyst (matriz en ApplicationPolicy).
class ImportBatchPolicy < ApplicationPolicy
  def index? = member_at_least?(:viewer)
  def show? = index? && same_organization?
  def create? = member_at_least?(:analyst) && same_organization?
  # Confirmar que la cabecera no cuadra con la hoja: quien puede subir.
  def confirm_header? = create?
  # Procesar de nuevo un lote que falló: quien puede subir.
  def retry? = create?

  private
    def same_organization?
      record.organization_id == membership.organization_id
    end
end
