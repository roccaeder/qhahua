module Review
  # Los grupos que el worker armó y que nadie decidió todavía, con lo que pesan.
  #
  #   query = Review::PendingGroupsQuery.new
  #   query.call                 # => [Group, …] de más a menos FOB
  #   query.find("aligner")      # => Group o nil
  #   query.examples("aligner")  # => [Example, …] las 5 descripciones de más FOB
  #
  # Una fila está pendiente si no tiene subcategoría, tiene grupo y nadie
  # decidió su descripción. Al decidir, el grupo sale de la lista enseguida,
  # aunque el worker todavía no haya reclasificado sus filas.
  #
  # Sin paginación: son unos cientos de grupos y la lista se muestra completa.
  class PendingGroupsQuery
    Group = Data.define(:name, :rows_count, :fob_usd, :suggested_family_id, :confidence)
    Example = Data.define(:description, :rows_count, :fob_usd)

    EXAMPLES = 5
    DESCRIPTION = "COALESCE(normalized_import_items.commercial_description, '')".freeze
    GROUP_COLUMNS = [
      :description_group,
      Arel.sql("COUNT(*)"),
      Arel.sql("SUM(fob_usd)"),
      # Si el grupo se parece a una subcategoría, el worker la dejó como candidata.
      Arel.sql("MAX(candidate_family_ids[1]) FILTER (WHERE review_reason = 'suggested')"),
      Arel.sql("MAX(classification_confidence)")
    ].freeze
    BY_FOB = Arel.sql("SUM(fob_usd) DESC NULLS LAST")

    def call
      grouped(pending.order(BY_FOB, :description_group)).map { |values| Group.new(*values) }
    end

    def find(name)
      grouped(in_group(name)).first&.then { |values| Group.new(*values) }
    end

    def examples(name)
      in_group(name).group(:commercial_description).order(BY_FOB).limit(EXAMPLES)
        .pluck(:commercial_description, Arel.sql("COUNT(*)"), Arel.sql("SUM(fob_usd)"))
        .map { |values| Example.new(*values) }
    end

    # Las descripciones distintas del grupo: lo que se guarda en la memoria.
    # Una descripción vacía se guarda como "", igual que la compara el worker.
    def descriptions(name)
      in_group(name).distinct.pluck(Arel.sql(DESCRIPTION))
    end

    def rows_count(name)
      in_group(name).count
    end

    private
      def grouped(scope)
        scope.group(:description_group).pluck(*GROUP_COLUMNS)
      end

      def in_group(name)
        pending.where(description_group: name)
      end

      def pending
        decided = DescriptionDecision.where("description_decisions.description = #{DESCRIPTION}")
        ImportItem.where(product_family_id: nil).where.not(description_group: nil).where.not(decided.arel.exists)
      end
  end
end
