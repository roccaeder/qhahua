# Opciones de los selectores con los que se asocian los registros del catálogo.
module CatalogHelper
  # Texto propio de la pantalla actual. Las vistas son compartidas, así que no
  # sirve la búsqueda relativa t(".title").
  def screen_t(key, **options)
    t("catalog.#{controller_name}.#{key}", **options)
  end

  def category_options
    Catalog::Category.order(:name).map { |category| [ category.name, category.id ] }
  end

  # Con la categoría delante: dos subcategorías pueden llamarse igual.
  def subcategory_options
    Catalog::Subcategory.preload(:category).map { |subcategory| [ subcategory_label(subcategory), subcategory.id ] }.sort_by(&:first)
  end

  def subcategory_label(subcategory)
    "#{subcategory.category.name} › #{subcategory.name}"
  end

  def product_family_options
    Catalog::ProductFamily.preload(subcategory: :category)
      .map { |family| [ product_family_label(family), family.id ] }.sort_by(&:first)
  end

  def product_family_label(family)
    "#{subcategory_label(family.subcategory)} › #{family.name}"
  end

  def unit_options
    Catalog::Unit.order(:name).map { |unit| [ "#{unit.name} (#{unit.symbol})", unit.id ] }
  end
end
