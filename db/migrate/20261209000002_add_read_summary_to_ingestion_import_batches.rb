# Lo que el worker de Python leyó del Excel: el periodo y los registros que
# declara la cabecera, las filas que trae la hoja y cuántas tienen errores.
# La diferencia entre declarados y leídos se calcula con las dos columnas.
class AddReadSummaryToIngestionImportBatches < ActiveRecord::Migration[8.1]
  def change
    change_table :import_batches, bulk: true do |t|
      t.date :period_from
      t.date :period_to
      t.integer :declared_rows
      t.integer :rows_read
      t.integer :rows_with_errors
    end
  end
end
