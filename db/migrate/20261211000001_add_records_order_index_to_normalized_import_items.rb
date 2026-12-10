# Lista completa de registros (Records): de la importación más reciente a la
# más antigua, paginada por cursor. Las filas sin fecha van al final: se ordenan
# como '-infinity', así el cursor es una sola comparación (fecha, id) < (…) que
# el índice resuelve directo y la página 70 cuesta lo mismo que la primera.
class AddRecordsOrderIndexToNormalizedImportItems < ActiveRecord::Migration[8.1]
  def change
    add_index :normalized_import_items,
      "organization_id, COALESCE(declared_on, '-infinity'::date) DESC, id DESC",
      name: "index_normalized_import_items_records_order"
  end
end
