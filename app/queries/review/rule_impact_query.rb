module Review
  # Cuánto cambiaría una regla antes de guardarla: las filas cuya descripción
  # tiene todas sus palabras y que hoy no están en esa subcategoría. Las
  # decididas a mano no cuentan: la memoria va antes que las reglas.
  #
  #   Review::RuleImpactQuery.new.call(keywords: "caja almacenamiento", family_id: 3)
  #   # => Impact(rows_count: 42, fob_usd: 1234.5)
  #
  # Compara palabras como el worker (classification.py): sin tildes, en
  # minúsculas, separadas por cualquier signo. Lo que el worker además
  # reconozca por similitud no se cuenta.
  class RuleImpactQuery
    Impact = Data.define(:rows_count, :fob_usd)

    DESCRIPTION = PendingGroupsQuery::DESCRIPTION
    WORDS = "regexp_split_to_array(lower(unaccent(#{DESCRIPTION})), '[^a-z0-9]+')".freeze
    # Igual que match_key en Catalog::ClassificationRule y words() en Python.
    WORD = /[a-z0-9]+/

    def call(keywords:, family_id:)
      words = I18n.transliterate(keywords.to_s).downcase.scan(WORD).uniq
      return Impact.new(rows_count: 0, fob_usd: 0) if words.empty?

      rows_count, fob_usd = affected(words, family_id).pick(Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(fob_usd), 0)"))
      Impact.new(rows_count:, fob_usd:)
    end

    private
      def affected(words, family_id)
        ImportItem.where("#{WORDS} @> ARRAY[?]::text[]", words)
          .where("product_family_id IS DISTINCT FROM ?", Integer(family_id, exception: false))
          .where.not(DescriptionDecision.where("description_decisions.description = #{DESCRIPTION}").arel.exists)
      end
  end
end
