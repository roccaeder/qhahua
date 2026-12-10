module Catalog
  # Una página de una tabla del catálogo, ordenada por nombre, con búsqueda y
  # filtros. Pagina por cursor: el id de la última fila vista.
  class ListQuery
    PAGE_SIZE = 25

    # total: cuántas filas coinciden con la búsqueda y los filtros, en todas las páginas.
    Page = Data.define(:records, :next_cursor, :total)

    def initialize(relation, page_size: PAGE_SIZE)
      @relation = relation
      @page_size = page_size
    end

    def call(search: nil, filters: {}, after: nil)
      scope = matching(search).where(filters.compact_blank)
      records = following(scope, after).order(sort_name, table[:id]).limit(@page_size + 1).to_a
      page = records.first(@page_size)

      Page.new(records: page, next_cursor: (page.last.id if records.size > @page_size), total: scope.count)
    end

    private
      # Sin distinguir mayúsculas ni tildes.
      def matching(search)
        return @relation if search.blank?

        pattern = Arel::Nodes.build_quoted("%#{@relation.klass.sanitize_sql_like(search.strip)}%")
        @relation.where(unaccent(table[:name]).matches(unaccent(pattern)))
      end

      def following(scope, after)
        last = @relation.klass.find_by(id: after) if after.present?
        return scope unless last

        last_name = lower(Arel::Nodes.build_quoted(last.name))
        scope.where(sort_name.gt(last_name).or(sort_name.eq(last_name).and(table[:id].gt(last.id))))
      end

      def table = @relation.klass.arel_table
      def sort_name = lower(table[:name])
      def lower(node) = Arel::Nodes::NamedFunction.new("lower", [ node ])
      def unaccent(node) = Arel::Nodes::NamedFunction.new("unaccent", [ node ])
  end
end
