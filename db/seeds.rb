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
