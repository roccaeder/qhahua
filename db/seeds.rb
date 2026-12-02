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
