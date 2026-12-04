# Fachada del módulo Catalog: la única puerta de entrada para el resto de la app.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Catalog
  module_function

  # Árbol completo de la empresa, con sus tres niveles ya cargados y ordenados.
  #
  #   Catalog.taxonomy_for(organization)
  #   # => Result.ok([ category, … ])
  #
  # Para recorrer el árbol, Current.organization debe ser esa misma empresa.
  def taxonomy_for(organization)
    Current.set(organization: organization) do
      Result.ok(Category.includes(subcategories: { product_families: :unit }).order(:name).to_a)
    end
  end
end
