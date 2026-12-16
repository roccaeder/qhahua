# Descargas a Excel (#80). Rails crea el pedido en "queued"; el worker de
# Python lo pasa a "processing" y termina en "completed" (con las filas) o
# "failed". El archivo queda en el almacenamiento con file_key.
class CreateExportRequests < ActiveRecord::Migration[8.1]
  STATUSES = %w[queued processing completed failed].freeze

  def change
    create_table :export_requests do |t|
      t.references :organization, null: false, foreign_key: true
      t.references :requested_by, null: false, foreign_key: { to_table: :users }
      t.string :status, null: false, default: "queued"
      # Records::Filter#to_params: el mismo filtro de la pantalla.
      t.jsonb :filter, null: false, default: {}
      t.string :file_key, null: false
      t.integer :row_count
      t.datetime :completed_at
      t.timestamps
    end
    add_index :export_requests, :file_key, unique: true
    add_check_constraint :export_requests, "status IN (#{STATUSES.map { |status| "'#{status}'" }.join(", ")})",
      name: "export_requests_status_valid"
  end
end
