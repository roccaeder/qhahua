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

  # Lo que hace falta para crear una familia desde otro módulo: dónde va
  # (subcategoría, con su categoría) y en qué unidad se comparan sus precios.
  #
  #   Catalog.family_form_options(organization)
  #   # => Result.ok(FamilyFormOptions(parents: { 4 => "Menaje › Termos" }, units: { 2 => "Litro (L)" }))
  FamilyFormOptions = Data.define(:parents, :units)

  def family_form_options(organization)
    Current.set(organization: organization) do
      parents = Subcategory.preload(:category).to_h { |parent| [ parent.id, "#{parent.category.name} › #{parent.name}" ] }
      units = Unit.order(:name).to_h { |unit| [ unit.id, "#{unit.name} (#{unit.symbol})" ] }
      Result.ok(FamilyFormOptions.new(parents: parents.sort_by { |_id, label| label }.to_h, units: units))
    end
  end

  # Crea una familia y devuelve su id. La revisión la usa para clasificar un
  # grupo que el catálogo todavía no tiene.
  #
  #   Catalog.create_family(organization: org, parent_id: 4, name: "Alineadores", unit_id: 2)
  #   # => Result.ok(17)
  #   # => Result.failure(:invalid_family, messages: [ "Nombre ya está en uso" ])
  def create_family(organization:, parent_id:, name:, unit_id:)
    Current.set(organization: organization) do
      family = ProductFamily.new(subcategory: Subcategory.find_by(id: parent_id), unit: Unit.find_by(id: unit_id), name: name)
      next Result.ok(family.id) if family.save

      Result.failure(:invalid_family, messages: family.errors.full_messages)
    end
  end

  RULE_ADDED = "catalog.rule_added".freeze

  # Guarda una regla y avisa con catalog.rule_added para reclasificar las filas
  # ya cargadas. Una sola palabra genérica ("caja") se rechaza.
  #
  #   Catalog.add_rule(organization: org, family_id: 3, keywords: "caja almacenamiento")
  #   # => Result.ok(12)
  #   # => Result.failure(:invalid_rule, messages: [ "Palabras clave no puede ser solo «caja»: …" ])
  def add_rule(organization:, family_id:, keywords:, events: EventBus)
    Current.set(organization: organization) do
      rule = ClassificationRule.new(product_family: ProductFamily.find_by(id: family_id), name: keywords)
      next Result.failure(:invalid_rule, messages: rule.errors.full_messages) unless rule.save

      events.publish(RULE_ADDED, organization_id: organization.id, rule_id: rule.id)
      Result.ok(rule.id)
    end
  end
end
