# retryable: el worker de Python lo marca cuando un trabajo falló por algo
# temporal (la base o el disco no respondieron) y vale la pena procesarlo de
# nuevo. Si el archivo no sirve, reintentar falla igual: queda en false.
class AddRetryableToIngestionPipelineJobs < ActiveRecord::Migration[8.1]
  def change
    add_column :pipeline_jobs, :retryable, :boolean, null: false, default: false
  end
end
