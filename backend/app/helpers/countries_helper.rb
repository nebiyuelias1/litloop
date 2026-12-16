module CountriesHelper
  # Flag + country name for an ISO alpha-2 code. The name is rendered in
  # English and swapped for the reader's language by the region-name
  # controller (Intl.DisplayNames), since Rails ships no country names for
  # am/zh.
  def country_label(code, css_class: nil)
    name = CountryCodes.name_for(code)
    return if name.blank?

    tag.span(class: css_class) do
      safe_join([
        tag.span(CountryCodes.flag_for(code), aria: { hidden: true }),
        " ",
        tag.span(name, data: { controller: "region-name", region_name_code_value: code })
      ])
    end
  end
end
