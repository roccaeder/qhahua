# Avance del lote en la pantalla de carga:
# - current_step: el paso en que va el worker de Python (check, clean,
#   classify, load). Queda en el último paso si el lote falla.
# - header_warning_confirmed_*: quién confirmó, y cuándo, que la cabecera
#   declara otra cantidad de registros que los que trae la hoja.
class AddProgressToIngestionImportBatches < ActiveRecord::Migration[8.1]
  def change
    add_column :import_batches, :current_step, :string
    add_check_constraint :import_batches,
      "current_step IS NULL OR current_step IN ('check', 'clean', 'classify', 'load')",
      name: "import_batches_current_step_valid"

    add_reference :import_batches, :header_warning_confirmed_by, foreign_key: { to_table: :users }
    add_column :import_batches, :header_warning_confirmed_at, :datetime
  end
end
