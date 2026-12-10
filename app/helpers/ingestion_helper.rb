# Formato de la pantalla de carga: periodos, porcentajes y estados de un lote.
# Los montos se formatean con Money.
module IngestionHelper
  PERIOD_FORMAT = "%b-%Y".freeze

  # "oct-2026" si el Excel cubre un mes; "ene-2023 – nov-2026" si cubre varios.
  def batch_period(batch)
    return unless batch.period_from

    from, to = [ batch.period_from, batch.period_to ].map { |date| l(date, format: PERIOD_FORMAT) }
    from == to ? from : "#{from} – #{to}"
  end

  def share_percent(share, precision: 1)
    return "–" unless share

    number_to_percentage(share * 100, precision: precision, format: "%n%")
  end

  # Por qué falló, para personas. Una falla temporal guarda un error técnico
  # (para el log): se muestra un aviso fijo. Una permanente ya trae el motivo
  # en español, escrito por el worker.
  def failure_message(batch)
    return t("ingestion.import_batches.result.temporary_failure") if batch.retryable?

    batch.failed_job&.last_error || t("ingestion.import_batches.result.failed")
  end

  # Estado en el historial: "Completa", "N por revisar", "En cola"…
  def batch_status_pill(batch, stats)
    variant, text =
      if batch.status == "completed" && stats.review_rows.positive?
        [ "warn", t("ingestion.history.to_review", count: stats.review_rows, rows: number_with_delimiter(stats.review_rows)) ]
      elsif batch.status == "completed" then [ "good", t("ingestion.history.complete") ]
      elsif batch.status == "failed" then [ "bad", t("ingestion.statuses.failed") ]
      else [ "accent", t("ingestion.statuses.#{batch.status}") ]
      end
    tag.span(text, class: "pill pill-#{variant}")
  end
end
