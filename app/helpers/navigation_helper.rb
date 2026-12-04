# Opciones del menú lateral. Al construir una sección, basta con ponerle su ruta;
# sin ruta se muestra como "pronto".
module NavigationHelper
  Item = Data.define(:key, :icon, :path)

  def navigation_sections
    return {} unless Current.organization

    {
      data: [ Item.new(:upload, :upload, nil), Item.new(:review, :review, nil) ],
      intelligence: [ Item.new(:market, :market, nil), Item.new(:analysis, :analysis, nil) ],
      administration: administration_items
    }.reject { |_section, items| items.empty? }
  end

  def current_section?(item)
    item.path.present? && request.path.start_with?(item.path)
  end

  private
    def administration_items
      items = []
      items << Item.new(:members, :members, members_path(Current.organization)) if allowed_to?(Identity::Membership, :index?)
      items << Item.new(:catalog, :catalog, catalog_path(Current.organization)) if allowed_to?(Catalog::Category, :index?)
      items
    end
end
