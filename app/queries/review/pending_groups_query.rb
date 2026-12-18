module Review
  # Los grupos que el worker armó y que nadie decidió todavía, con lo que pesan.
  #
  #   query = Review::PendingGroupsQuery.new
  #   page = query.call(after: params[:after])
  #   page.records               # => hasta 50 Group, de más a menos FOB
  #   page.next_cursor           # => "1234.5_caja", o nil si no hay más
  #   query.summary              # => Summary: totales de la cola y avance
  #   query.groups_count         # => cuántos grupos esperan (para el menú)
  #   query.find("aligner")      # => Group o nil
  #   query.examples("aligner")  # => [Example, …] todas sus descripciones, de más FOB
  #
  # Una fila está pendiente si no tiene subcategoría, tiene grupo y nadie
  # decidió su descripción. Al decidir, el grupo sale de la lista enseguida,
  # aunque el worker todavía no haya reclasificado sus filas.
  #
  # Pagina por cursor (keyset), nunca con OFFSET: el cursor es el FOB y el
  # nombre del último grupo visto. Un grupo sin FOB se ordena como -1 (al final).
  class PendingGroupsQuery
    Group = Data.define(:name, :rows_count, :fob_usd, :suggested_family_id, :confidence)
    Example = Data.define(:description, :rows_count, :fob_usd)
    Page = Data.define(:records, :next_cursor)
    # classified_fob_usd: el FOB de la empresa con subcategoría o asignado a una.
    # Lo marcado "no clasificar" está revisado pero no clasificado: no suma.
    Summary = Data.define(:groups_count, :rows_count, :fob_usd, :classified_fob_usd, :total_fob_usd, :decisions_count) do
      def classified_share
        total_fob_usd.positive? ? classified_fob_usd / total_fob_usd : 0
      end
    end

    PAGE_SIZE = 50
    DESCRIPTION = "COALESCE(normalized_import_items.commercial_description, '')".freeze
    SORT_FOB = "COALESCE(SUM(fob_usd), -1)".freeze
    # "1234.5_caja"; el nombre puede traer cualquier carácter, también "_".
    CURSOR_FORMAT = /\A(?<fob>-1|\d+(?:\.\d+)?)_(?<name>.+)\z/m
    GROUP_COLUMNS = [
      :description_group,
      Arel.sql("COUNT(*)"),
      Arel.sql("SUM(fob_usd)"),
      # Si el grupo se parece a una subcategoría, el worker la dejó como candidata.
      Arel.sql("MAX(candidate_family_ids[1]) FILTER (WHERE review_reason = 'suggested')"),
      Arel.sql("MAX(classification_confidence)")
    ].freeze
    BY_FOB = Arel.sql("SUM(fob_usd) DESC NULLS LAST")

    def initialize(page_size: PAGE_SIZE)
      @page_size = page_size
    end

    def call(after: nil)
      scope = following(pending, after).order(Arel.sql("#{SORT_FOB} DESC, description_group DESC")).limit(@page_size + 1)
      groups = grouped(scope).map { |values| Group.new(*values) }
      page = groups.first(@page_size)
      Page.new(records: page, next_cursor: (cursor_for(page.last) if groups.size > @page_size))
    end

    def summary
      groups_count, rows_count, fob_usd = pending.pick(Arel.sql("COUNT(DISTINCT description_group)"),
        Arel.sql("COUNT(*)"), Arel.sql("COALESCE(SUM(fob_usd), 0)"))
      classified_fob_usd, total_fob_usd = ImportItem.pick(
        Arel.sql("COALESCE(SUM(fob_usd) FILTER (WHERE product_family_id IS NOT NULL OR EXISTS (#{assigned.to_sql})), 0)"),
        Arel.sql("COALESCE(SUM(fob_usd), 0)"))
      Summary.new(groups_count:, rows_count:, fob_usd:, classified_fob_usd:, total_fob_usd:,
        decisions_count: ReviewDecision.count)
    end

    def groups_count = pending.distinct.count(:description_group)

    def find(name)
      grouped(in_group(name)).first&.then { |values| Group.new(*values) }
    end

    # Cada descripción con lo que pesa, para elegir cuáles separar del grupo.
    # Una descripción vacía sale como "", igual que en descriptions.
    def examples(name)
      in_group(name).group(Arel.sql(DESCRIPTION)).order(BY_FOB, Arel.sql(DESCRIPTION))
        .pluck(Arel.sql(DESCRIPTION), Arel.sql("COUNT(*)"), Arel.sql("SUM(fob_usd)"))
        .map { |values| Example.new(*values) }
    end

    # Las descripciones distintas del grupo: lo que se guarda en la memoria.
    # Una descripción vacía se guarda como "", igual que la compara el worker.
    def descriptions(name)
      in_group(name).distinct.pluck(Arel.sql(DESCRIPTION))
    end

    # Las filas del grupo, o solo las de esas descripciones.
    def rows_count(name, descriptions: nil)
      scope = in_group(name)
      scope = scope.where("#{DESCRIPTION} IN (?)", descriptions) if descriptions
      scope.count
    end

    private
      def grouped(scope)
        scope.group(:description_group).pluck(*GROUP_COLUMNS)
      end

      def in_group(name)
        pending.where(description_group: name)
      end

      def pending
        ImportItem.where(product_family_id: nil).where.not(description_group: nil).where.not(decisions.arel.exists)
      end

      # Las decisiones sobre la descripción de cada fila (subconsulta correlacionada).
      def decisions
        DescriptionDecision.where("description_decisions.description = #{DESCRIPTION}")
      end

      def assigned = decisions.where.not(product_family_id: nil)

      # Lo que viene después del último grupo visto. Un cursor mal formado
      # (editado a mano) vuelve a la primera página.
      def following(scope, after)
        match = CURSOR_FORMAT.match(after.to_s)
        return scope unless match

        scope.having("(#{SORT_FOB}, description_group) < (CAST(? AS numeric), ?)", match[:fob], match[:name])
      end

      def cursor_for(group) = "#{group.fob_usd&.to_s("F") || -1}_#{group.name}"
  end
end
