# Estilos de los correos. Van en cada etiqueta porque los programas de correo no
# leen la hoja de la app: por eso los colores se repiten aquí (tema claro).
module MailerStyleHelper
  MAIL_STYLES = {
    body: "margin:0; padding:24px 12px; background-color:#f3f5f7; color:#15212b; font-family:'IBM Plex Sans','Segoe UI',Arial,sans-serif; font-size:15px; line-height:1.5;",
    card: "max-width:480px; margin:0 auto; background-color:#ffffff; border:1px solid #dde3e8; border-radius:10px; overflow:hidden;",
    header: "padding:16px 24px; background-color:#0b6772; color:#ffffff; font-size:18px; font-weight:600;",
    content: "padding:8px 24px 16px;",
    button: "display:inline-block; padding:10px 18px; border-radius:8px; background-color:#0b6772; color:#ffffff; font-weight:600; text-decoration:none;",
    link: "color:#0b6772;",
    muted: "color:#5c6c79; font-size:13px;",
    footer: "max-width:480px; margin:12px auto 0; text-align:center; color:#5c6c79; font-size:12px;"
  }.freeze

  def mail_style(name)
    MAIL_STYLES.fetch(name)
  end
end
