module Ingestion
  # Lo que cargó cada lote: filas, cuántas se resolvieron solas y cuántas
  # esperan revisión (con su valor FOB, que ordena la cola de revisión).
  #
  #   stats = BatchStatsQuery.new.call([batch.id])
  #   stats[batch.id].review_rows # un lote sin filas cargadas da EMPTY
  class BatchStatsQuery
    # Una fila necesita a un analista si la clasificación dejó un motivo o si
    # su precio es atípico.
    NEEDS_REVIEW = "review_reason IS NOT NULL OR is_outlier".freeze

    Stats = Data.define(:rows_loaded, :auto_rows, :review_rows, :review_fob) do
      # Proporción resuelta sola (0..1), o nil si el lote no cargó filas.
      def auto_share = (Rational(auto_rows, rows_loaded) if rows_loaded.positive?)
    end

    EMPTY = Stats.new(rows_loaded: 0, auto_rows: 0, review_rows: 0, review_fob: Money.usd(0))

    def call(batch_ids)
      NormalizedImportItem.where(import_batch_id: batch_ids).group(:import_batch_id).pluck(
        :import_batch_id,
        Arel.sql("count(*)"),
        Arel.sql("count(*) FILTER (WHERE NOT (#{NEEDS_REVIEW}))"),
        Arel.sql("count(*) FILTER (WHERE #{NEEDS_REVIEW})"),
        Arel.sql("coalesce(sum(fob_usd) FILTER (WHERE #{NEEDS_REVIEW}), 0)")
      ).to_h do |batch_id, rows_loaded, auto_rows, review_rows, review_fob|
        [ batch_id, Stats.new(rows_loaded:, auto_rows:, review_rows:, review_fob: Money.usd(review_fob)) ]
      end.tap { |stats| stats.default = EMPTY }
    end
  end
end
