# Descargas a Excel: todos los miembros piden y descargan (matriz en
# ApplicationPolicy). Un pedido solo lo ve su empresa, y el archivo se baja
# hasta 24 h después de terminar.
class ExportRequestPolicy < ApplicationPolicy
  def create? = member_at_least?(:viewer) && same_organization?
  def show? = create?
  def download? = show? && record.downloadable?

  private
    def same_organization?
      record.organization_id == membership.organization_id
    end
end
