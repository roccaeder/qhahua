# Formato de la pantalla de carga: periodos, montos y estados de un lote.
module IngestionHelper
  PERIOD_FORMAT = "%b-%Y".freeze
  THOUSAND = 1_000
  MILLION = 1_000_000

  # "oct-2026" si el Excel cubre un mes; "ene-2023 – nov-2026" si cubre varios.
  def batch_period(batch)
    return unless batch.period_from

    from, to = [ batch.period_from, batch.period_to ].map { |date| l(date, format: PERIOD_FORMAT) }
    from == to ? from : "#{from} – #{to}"
  end

  # Como en el demo: "US$ 1,51 M", "US$ 48,9 k" o "US$ 12,30".
  def compact_usd(amount)
    amount = amount.to_d
    value, precision, suffix =
      if amount.abs >= MILLION then [ amount / MILLION, 2, " M" ]
      elsif amount.abs >= THOUSAND then [ amount / THOUSAND, 1, " k" ]
      else [ amount, 2, "" ]
      end
    "US$ #{number_with_precision(value, precision: precision)}#{suffix}"
  end

  def share_percent(share, precision: 1)
    return "–" unless share

    number_to_percentage(share * 100, precision: precision, format: "%n%")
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
