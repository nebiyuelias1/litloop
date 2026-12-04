require "test_helper"

class ReaderAvatarTest < ActiveSupport::TestCase
  test "the same seed always draws the same reader" do
    a = ReaderAvatar.new(seed: "user-42", initial: "M")
    b = ReaderAvatar.new(seed: "user-42", initial: "M")

    assert_equal a.features, b.features
    assert_equal a.to_svg, b.to_svg
  end

  test "different seeds draw different readers" do
    svgs = (1..50).map { |id| ReaderAvatar.new(seed: "user-#{id}", initial: "M").to_svg }

    assert_operator svgs.uniq.size, :>=, 45
  end

  test "every scene is reachable and none dominates" do
    scenes = (1..2000).map { |id| ReaderAvatar.new(seed: "user-#{id}", initial: "M").features[:scene] }
    counts = scenes.tally

    assert_equal ReaderAvatar::SCENES.sort, counts.keys.sort
    counts.each_value { |count| assert_in_delta 2000 / 7.0, count, 80 }
  end

  test "every scene renders a single well-formed svg" do
    ReaderAvatar::SCENES.each do |scene|
      avatar = ReaderAvatar.new(seed: "x", initial: "M")
      avatar.features[:scene] = scene

      doc = Nokogiri::XML(avatar.to_svg) { |config| config.strict }
      assert_equal "svg", doc.root.name, scene
    end
  end

  test "the drop cap shows the initial in the name's own script, escaped" do
    avatar = ReaderAvatar.new(seed: "x", initial: "ሰ")
    avatar.features[:scene] = :drop_cap_book
    assert_includes avatar.to_svg, ">ሰ</text>"

    avatar = ReaderAvatar.new(seed: "x", initial: "<")
    avatar.features[:scene] = :drop_cap_book
    assert_includes avatar.to_svg, ">&lt;</text>"
  end

  test "for(user) seeds from the id, so renaming keeps the same reader" do
    user = users(:one)
    before = ReaderAvatar.for(user).features

    user.name = "Someone Else"
    assert_equal before, ReaderAvatar.for(user).features
  end
end
