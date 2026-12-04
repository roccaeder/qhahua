require "test_helper"

# Cuida las reglas del diseño base: sin colores sueltos y texto legible en ambos temas.
class DesignSystemTest < ActiveSupport::TestCase
  STYLESHEET = Rails.root.join("app/assets/tailwind/application.css")
  FONTS_DIR = Rails.root.join("app/assets/fonts")

  # Clases de la paleta de Tailwind o colores escritos a mano.
  LOOSE_COLOR = /
    \b(?:bg|text|border|outline|ring|fill|stroke|decoration|shadow)-
    (?:(?:slate|gray|zinc|neutral|stone|red|orange|amber|yellow|lime|green|emerald|teal|cyan|
          sky|blue|indigo|violet|purple|fuchsia|pink|rose)-\d+|white|black|\[\#)
    | style="[^"]*color
  /x

  TEXT_RATIO = 4.5 # WCAG AA para texto
  BORDER_RATIO = 3.0 # WCAG AA para el borde de un campo

  TEXT_PAIRS = [
    %w[ink canvas], %w[ink surface], %w[ink surface-2],
    %w[muted canvas], %w[muted surface], %w[muted surface-2],
    %w[accent canvas], %w[accent surface], %w[accent accent-soft], %w[on-accent accent],
    %w[on-brand brand], %w[good good-soft], %w[warn warn-soft], %w[bad bad-soft], %w[bad surface]
  ].freeze

  test "views use only the product colors" do
    offenders = Dir[Rails.root.join("app/{views,helpers}/**/*.{erb,rb}")].flat_map do |path|
      File.readlines(path).filter_map.with_index(1) do |line, number|
        "#{path.delete_prefix("#{Rails.root}/")}:#{number}" if line.match?(LOOSE_COLOR)
      end
    end

    assert_empty offenders, "Usa los colores del diseño (README, «Estilos»)"
  end

  %w[light dark].each do |theme|
    test "text is readable in the #{theme} theme" do
      failures = TEXT_PAIRS.filter_map { |pair| low_contrast(theme, *pair, TEXT_RATIO) }

      assert_empty failures
    end

    test "field borders are visible in the #{theme} theme" do
      assert_nil low_contrast(theme, "line-strong", "surface", BORDER_RATIO)
    end
  end

  test "fonts are served by the app, with their license" do
    css = STYLESHEET.read
    urls = css.scan(/url\("([^"]+)"\)/).flatten

    assert_equal 6, urls.size
    urls.each { |url| assert FONTS_DIR.join(url).exist?, "falta #{url}" }
    assert FONTS_DIR.join("IBMPlex-LICENSE.txt").exist?
    assert_no_match %r{https?://}, css
  end

  private
    def low_contrast(theme, foreground, background, minimum)
      ratio = contrast(color(theme, foreground), color(theme, background))
      "#{foreground} sobre #{background}: #{ratio.round(2)} (mínimo #{minimum})" if ratio < minimum
    end

    # El primer bloque :root es el tema claro y el segundo el oscuro.
    def color(theme, name)
      blocks = STYLESHEET.read.scan(/:root \{(.*?)\}/m).flatten
      blocks.fetch(theme == "light" ? 0 : 1)[/--q-#{name}: (#\h{6});/, 1] || flunk("falta el color #{name}")
    end

    def contrast(first, second)
      lighter, darker = [ luminance(first), luminance(second) ].sort.reverse
      (lighter + 0.05) / (darker + 0.05)
    end

    def luminance(hex)
      red, green, blue = hex.delete("#").scan(/../).map do |channel|
        value = channel.to_i(16) / 255.0
        value <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055)**2.4
      end
      0.2126 * red + 0.7152 * green + 0.0722 * blue
    end
end
