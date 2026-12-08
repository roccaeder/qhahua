require "test_helper"

# Sin transacción de test: NOTIFY solo se entrega al confirmar, como en producción.
class Ingestion::WorkerNotifierTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  WAIT_SECONDS = 2

  test "sends the job id on the pipeline_jobs channel" do
    job = Struct.new(:id).new(4242)
    listener = listen_connection
    listener.exec("LISTEN #{Ingestion::PipelineJob::CHANNEL}")

    Ingestion::WorkerNotifier.new.call(job)

    received = nil
    listener.wait_for_notify(WAIT_SECONDS) { |channel, _pid, payload| received = [ channel, payload ] }
    assert_equal [ "pipeline_jobs", "4242" ], received
  ensure
    listener&.close
  end

  private
    def listen_connection
      config = ActiveRecord::Base.connection_db_config.configuration_hash
      PG.connect({ dbname: config[:database], host: config[:host], port: config[:port],
                   user: config[:username], password: config[:password] }.compact)
    end
end
