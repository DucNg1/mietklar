module ApplicationHelper
  # The brand mark: a roof over a section sign ("law about your home").
  # Same drawing as public/icon.svg, but colored via CSS so it follows the theme.
  def brand_logo(css_class: "logo")
    tag.svg(class: css_class, viewBox: "0 0 64 64", "aria-hidden": true) do
      safe_join([
        tag.rect(class: "logo__tile", width: 64, height: 64, rx: 14),
        tag.rect(class: "logo__ink", x: 40, y: 11, width: 5, height: 10, rx: 1),
        tag.polygon(class: "logo__ink", points: "32,8.5 54.5,27.5 51,31.5 32,15.5 13,31.5 9.5,27.5"),
        tag.text("§", class: "logo__ink logo__glyph", x: 32, y: 56, "text-anchor": "middle")
      ])
    end
  end
end
