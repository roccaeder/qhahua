# Fuera de mercado (#92): una marca, no una exclusión. La fila sigue
# clasificada y cuenta en los totales; Records la muestra marcada (el filtro
# llega con Exports, #80).
#
# - description_decisions: la revisión la recuerda por descripción.
# - review_decisions: el historial dice si se marcó.
# - normalized_import_items: el worker la copia de la memoria a cada fila.
class AddOutOfMarket < ActiveRecord::Migration[8.1]
  def change
    add_column :description_decisions, :out_of_market, :boolean, null: false, default: false
    add_column :review_decisions, :out_of_market, :boolean, null: false, default: false
    add_column :normalized_import_items, :out_of_market, :boolean, null: false, default: false
  end
end
