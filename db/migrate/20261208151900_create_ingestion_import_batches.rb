# Un lote por cada Excel subido: de qué empresa es, quién lo subió y en qué
# estado está. Los contadores de filas y el error se agregan con los issues
# que los usan (#57 en adelante).
class CreateIngestionImportBatches < ActiveRecord::Migration[8.1]
  STATUSES = %w[pending queued processing completed failed].freeze

  def change
    create_table :import_batches do |t|
      t.references :organization, null: false, foreign_key: true, index: false
      t.references :uploaded_by, null: false, foreign_key: { to_table: :users }
      t.string :status, null: false, default: "pending"
      # MD5 en base64 que Active Storage calcula en el navegador al subir.
      t.string :file_checksum, null: false
      t.timestamps
    end
    # El mismo archivo no se carga dos veces en una empresa; también sirve de
    # índice por organization_id.
    add_index :import_batches, %i[organization_id file_checksum], unique: true
    add_check_constraint :import_batches, "status IN (#{STATUSES.map { |status| "'#{status}'" }.join(", ")})",
      name: "import_batches_status_valid"
  end
end
