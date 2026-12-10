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

  # Nombre completo de cada familia de la empresa, ordenado: sirve para un
  # selector y para mostrar la familia de una fila sin una consulta por fila.
  #
  #   Catalog.family_labels(organization)
  #   # => Result.ok({ 3 => "Menaje › Termos › Termo", … })
  def family_labels(organization)
    Current.set(organization: organization) do
      labels = ProductFamily.preload(subcategory: :category).to_h do |family|
        [ family.id, [ family.subcategory.category.name, family.subcategory.name, family.name ].join(" › ") ]
      end
      Result.ok(labels.sort_by { |_id, label| label }.to_h)
    end
  end
end
