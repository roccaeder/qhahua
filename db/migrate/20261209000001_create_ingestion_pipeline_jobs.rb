# Cola de trabajos para el worker de Python. Rails inserta y avisa con
# pg_notify; Python toma cada trabajo con FOR UPDATE SKIP LOCKED.
class CreateIngestionPipelineJobs < ActiveRecord::Migration[8.1]
  STATUSES = %w[pending running completed failed].freeze

  def change
    create_table :pipeline_jobs do |t|
      t.references :organization, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :status, null: false, default: "pending"
      t.jsonb :payload, null: false
      t.integer :attempts, null: false, default: 0
      # Un reintento espera hasta esta hora antes de volver a tomarse.
      t.datetime :run_after, null: false, default: -> { "CURRENT_TIMESTAMP" }
      t.text :last_error
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
    # Lo único que busca el worker: lo pendiente, en orden.
    add_index :pipeline_jobs, %i[run_after id], where: "status = 'pending'", name: "index_pipeline_jobs_pending"
    add_check_constraint :pipeline_jobs, "status IN (#{STATUSES.map { |status| "'#{status}'" }.join(", ")})",
      name: "pipeline_jobs_status_valid"
  end
end
