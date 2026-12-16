# Opciones del menú lateral. Al construir una sección, basta con ponerle su ruta;
# sin ruta se muestra como "pronto", al final, en "Próximos módulos".
#
# count: cuántas cosas esperan en esa sección (se muestra si es mayor que 0).
module NavigationHelper
  Item = Data.define(:key, :icon, :path, :count) do
    def initialize(key:, icon:, path:, count: nil) = super
  end

  def navigation_sections
    return {} unless Current.organization

    sections = {
      data: [
        Item.new(:upload, :upload, import_batches_path(Current.organization)),
        Item.new(:records, :records, records_path(Current.organization)),
        Item.new(:review, :review, review_groups_path(Current.organization),
          Review.pending_groups_count(organization: Current.organization).value)
      ],
      intelligence: [ Item.new(:market, :market, nil), Item.new(:analysis, :analysis, nil) ],
      catalog: catalog_items,
      administration: administration_items
    }
    upcoming = sections.values.flatten.reject(&:path)

    sections.transform_values { |items| items.select(&:path) }
      .merge(upcoming: upcoming)
      .reject { |_section, items| items.empty? }
  end

  def current_section?(item)
    item.path.present? && request.path.start_with?(item.path)
  end

  private
    def catalog_items
      return [] unless allowed_to?(Catalog::Category, :index?)

      [
        Item.new(:categories, :categories, categories_path(Current.organization)),
        Item.new(:subcategories, :subcategories, subcategories_path(Current.organization)),
        Item.new(:product_families, :product_families, product_families_path(Current.organization)),
        Item.new(:units, :units, units_path(Current.organization)),
        Item.new(:materials, :materials, materials_path(Current.organization)),
        Item.new(:brands, :brands, brands_path(Current.organization)),
        Item.new(:classification_rules, :classification_rules, classification_rules_path(Current.organization))
      ]
    end

    def administration_items
      return [] unless allowed_to?(Identity::Membership, :index?)

      [ Item.new(:members, :members, members_path(Current.organization)) ]
    end
end
