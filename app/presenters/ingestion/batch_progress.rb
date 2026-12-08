module Ingestion
  # Los pasos de un lote tal como los muestra la pantalla de carga: el estado
  # de cada uno (hecho, en curso, con aviso, falló o pendiente), su texto y la
  # cifra que resume lo que hizo.
  #
  #   progress = BatchProgress.new(batch, stats)
  #   progress.percent           # 60
  #   progress.steps.first.state # :done
  class BatchProgress
    include ActionView::Helpers::NumberHelper

    STEPS = [ "upload", *ImportBatch::WORKER_STEPS ].freeze

    Step = Data.define(:key, :state, :detail, :metric) do
      def title = I18n.t("ingestion.progress.steps.#{key}.title")
    end

    def initialize(batch, stats)
      @batch = batch
      @stats = stats
    end

    def steps
      STEPS.each_with_index.map do |key, index|
        state = state_at(index)
        Step.new(key:, state:, detail: detail_for(key), metric: metric_for(key, state))
      end
    end

    def percent = (finished_steps * 100 / STEPS.size)

    private
      # Índice del paso en que va el lote; los anteriores están hechos.
      def current_index
        case @batch.status
        when "completed" then STEPS.size
        when "processing", "failed" then STEPS.index(@batch.current_step || ImportBatch::WORKER_STEPS.first)
        else 1 # La subida ya terminó: el lote espera al worker.
        end
      end

      def finished_steps = [ current_index, STEPS.size ].min

      def state_at(index)
        return finished_state(index) if index < current_index
        return :pending if index > current_index

        { "processing" => :run, "failed" => :fail }.fetch(@batch.status, :queued)
      end

      def finished_state(index)
        STEPS[index] == "check" && @batch.header_mismatch? ? :warn : :done
      end

      def detail_for(key)
        return I18n.t("ingestion.progress.steps.#{key}.detail") unless key == "check" && @batch.rows_read

        I18n.t("ingestion.progress.steps.check.counted",
          declared: number_with_delimiter(@batch.declared_rows), read: number_with_delimiter(@batch.rows_read))
      end

      def metric_for(key, state)
        return I18n.t("ingestion.progress.states.#{state}", default: "") unless state.in?(%i[done warn])

        case key
        when "upload" then number_to_human_size(@batch.file.byte_size)
        when "check" then check_metric(state)
        when "clean" then rows_with_errors_metric
        when "classify" then auto_share_metric
        when "load" then I18n.t("ingestion.progress.metrics.rows", count: @stats.rows_loaded, rows: number_with_delimiter(@stats.rows_loaded))
        end
      end

      # Las filas se cuentan al final de la lectura: antes no hay nada que decir.
      def check_metric(state)
        I18n.t("ingestion.progress.metrics.#{state == :warn ? :mismatch : :match}") if @batch.rows_read
      end

      def rows_with_errors_metric
        return unless @batch.rows_with_errors

        I18n.t("ingestion.progress.metrics.errors", count: @batch.rows_with_errors, rows: number_with_delimiter(@batch.rows_with_errors))
      end

      def auto_share_metric
        share = @stats.auto_share
        I18n.t("ingestion.progress.metrics.auto", percent: number_to_percentage(share * 100, precision: 1, format: "%n%")) if share
      end
  end
end
