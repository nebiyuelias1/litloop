require "test_helper"

# Without rails-i18n, every locale uses the default English pluralizer, which
# looks up :one when count == 1. A plural hash with only :other raises
# I18n::InvalidPluralizationData, so every plural entry must define both.
class LocalePluralizationTest < ActiveSupport::TestCase
  Dir[Rails.root.join("config/locales/*.yml")].each do |file|
    test "#{File.basename(file)} plural entries define :one alongside :other" do
      missing = []
      walk = lambda do |node, path|
        next unless node.is_a?(Hash)
        missing << path.join(".") if node.key?("other") && !node.key?("one")
        node.each { |key, value| walk.call(value, path + [ key ]) }
      end
      walk.call(YAML.load_file(file), [])

      assert_empty missing, "Plural entries missing `one:` in #{File.basename(file)}"
    end
  end
end
