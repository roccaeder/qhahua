# Datos de ejemplo. Se pueden correr varias veces sin duplicar nada:
#   bin/rails db:seed

if Rails.env.development?
  # Solo para entrar en local. Nunca se crea en test ni en producción.
  dev_email = "admin@qhahua.test"
  dev_password = "qhahua-dev-2026"

  User.find_or_create_by!(email_address: dev_email) do |user|
    user.password = dev_password
  end

  puts "Usuario de desarrollo: #{dev_email} / #{dev_password}"
end

if Rails.env.development?
  user = User.find_by!(email_address: "admin@qhahua.test")
  organization = Identity::Organization.find_or_create_by!(slug: "acme") { |org| org.name = "Acme S.A.C." }
  Identity::Membership.find_or_create_by!(user: user, organization: organization) { |m| m.role = :owner }

  puts "Empresa de ejemplo: #{organization.name} (/o/#{organization.slug})"

  # Segunda empresa para probar el selector del encabezado.
  second = Identity::Organization.find_or_create_by!(slug: "globex") { |org| org.name = "Globex" }
  Identity::Membership.find_or_create_by!(user: user, organization: second) { |m| m.role = :viewer }

  puts "Empresa de ejemplo: #{second.name} (/o/#{second.slug})"
end

if Rails.env.development?
  # Taxonomía de ejemplo para Acme. Los nombres son genéricos, no datos reales.
  taxonomy = {
    "Termos" => [ "Hasta 1 litro", "Más de 1 litro" ],
    "Botellas térmicas" => [ "Hasta 500 ml", "Más de 500 ml" ],
    "Tomatodos" => [],
    "Vasos y tazas térmicas" => [],
    "Contenedores de comida" => [],
    "Jarras y dispensadores" => []
  }

  Current.set(organization: Identity::Organization.find_by!(slug: "acme")) do
    units = { "Unidad" => "und", "Litro" => "L", "Kilogramo" => "kg" }.to_h do |name, symbol|
      [ name, Catalog::Unit.find_or_create_by!(name: name) { |unit| unit.symbol = symbol } ]
    end
    category = Catalog::Category.find_or_create_by!(name: "Térmicos y contenedores")

    taxonomy.each do |subcategory_name, family_names|
      subcategory = category.subcategories.find_or_create_by!(name: subcategory_name)
      family_names.each do |family_name|
        subcategory.product_families.find_or_create_by!(name: family_name) { |family| family.unit = units.fetch("Unidad") }
      end
    end
  end

  puts "Catálogo de ejemplo en /o/acme/categories"
end

if Rails.env.development?
  # Materiales y marcas de ejemplo para Acme. Las marcas son inventadas.
  Current.set(organization: Identity::Organization.find_by!(slug: "acme")) do
    [ "Acero inoxidable", "Plástico", "Vidrio", "Aluminio", "Metal (otro)", "Sin identificar" ].each do |name|
      Catalog::Material.find_or_create_by!(name: name)
    end

    [ "Sin marca", "Andina" ].each { |name| Catalog::Brand.find_or_create_by!(name: name) }
  end

  puts "Atributos de ejemplo en /o/acme/materials"
end
