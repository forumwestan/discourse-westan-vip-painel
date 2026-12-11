# Standalone unit checks. Rails/Discourse request coverage lives in spec/requests.
require "minitest/autorun"
require "json"
require "ostruct"

# Minimal stand-ins for ActiveSupport and database models, never loaded in production.
class Object
  def blank?; respond_to?(:empty?) ? !!empty? : !self; end
  def present?; !blank?; end
  def presence; self if present?; end
end
class Array
  def filter_map; map { |item| yield(item) }.compact; end unless method_defined?(:filter_map)
end
module Discourse
  class InvalidAccess < StandardError; end
  class InvalidParameters < StandardError; end
end
module UserField
  class << self; attr_accessor :values; end
  class Options
    def order(*); self; end
    def pluck(*); UserField.values; end
  end
  def self.find_by(**); values.nil? ? nil : OpenStruct.new(user_field_options: Options.new); end
end
module PluginStore
  class << self
    attr_accessor :data
    def get(plugin, key); (data || {})["#{plugin}:#{key}"]; end
    def set(plugin, key, value); self.data ||= {}; data["#{plugin}:#{key}"] = value; end
  end
end
SiteSetting = OpenStruct.new
module WestanVipPainel
  PLUGIN_NAME = "discourse-westan-vip-painel"
  CUSTOM_FIELDS = {
    theme_id: "westan_vip_theme_id", nickname_style_id: "westan_vip_nickname_style_id",
    verified_enabled: "westan_vip_verified_enabled", badge_enabled: "westan_vip_badge_enabled",
    custom_card_enabled: "westan_vip_custom_card_enabled", custom_title: "westan_vip_custom_title",
    custom_logo_url: "westan_vip_custom_logo_url", custom_background_url: "westan_vip_custom_background_url",
    custom_badge_name: "westan_vip_custom_badge_name", custom_badge_public: "westan_vip_custom_badge_public",
    nickname_effect: "westan_vip_nickname_effect", nickname_effect_color: "westan_vip_nickname_effect_color"
  }
end
require_relative "../lib/westan_vip_painel/preferences"
require_relative "../lib/westan_vip_painel/colors"

class PremiumPermissionsTest < Minitest::Test
  P = WestanVipPainel::Preferences
  C = WestanVipPainel::Colors
  def setup
    PluginStore.data = {}
    UserField.values = ["Dourado"]
    SiteSetting.westan_vip_painel_enabled = true
    SiteSetting.westan_vip_painel_group = "vip"
    SiteSetting.westan_vip_painel_premium_group = "vip_elegivel"
    SiteSetting.westan_vip_painel_color_field_id = 6
    SiteSetting.westan_vip_painel_colors_json = '[{"value":"dourado","from":"#D97706","to":"#FDE68A"}]'
    SiteSetting.westan_vip_painel_themes_json = '[{"id":"gaga","enabled":true,"logoUrl":"https://example.org/logo.png"}]'
    SiteSetting.westan_vip_painel_nickname_styles_json = '[{"id":"orchid","name":"Orchid","from":"#EC4899","to":"#A855F7"}]'
    @user = OpenStruct.new(id: 12, username: "Blair", name: "Blair", groups: [], custom_fields: {})
  end
  def group(name); @user.groups << OpenStruct.new(name: name, id: name == "vip" ? 10 : 20); end
  def test_purple_before_launch_is_admin_only
    SiteSetting.westan_vip_painel_purple_launched = false
    SiteSetting.westan_vip_painel_purple_group = "premium_purple"
    group("premium_purple")
    @user.custom_fields["westan_vip_nickname_effect"] = "puff"
    refute P.purple?(@user)
    refute P.can_use?(@user)
    @user.admin = true
    assert P.purple?(@user)
    assert P.can_use?(@user)
    assert_equal "puff", P.payload(@user)[:nickname_effect]
  end
  def test_purple_after_launch_uses_group_and_rejects_unknown_effects
    SiteSetting.westan_vip_painel_purple_launched = true
    SiteSetting.westan_vip_painel_purple_group = "premium_purple"
    group("premium_purple")
    @user.custom_fields["westan_vip_nickname_effect"] = "spin"
    assert P.purple?(@user)
    refute P.premium?(@user)
    assert_equal "spin", P.selection(@user)[:nickname_effect]
    @user.custom_fields["westan_vip_nickname_effect"] = "<script>"
    assert_equal "none", P.payload(@user)[:nickname_effect]
  end
  def test_effect_color_comes_from_the_admin_catalog
    SiteSetting.westan_vip_painel_purple_launched = true
    SiteSetting.westan_vip_painel_purple_group = "premium_purple"
    SiteSetting.westan_vip_painel_purple_colors_json =
      '[{"id":"azul","name":"Azul","color":"#2563eb"},{"id":"off","color":"#000000","enabled":false},{"id":"ruim","color":"red"}]'
    group("premium_purple")
    assert_equal %w[azul], P.effect_colors.map { |item| item["id"] }
    assert_equal %w[azul off], P.effect_colors(include_disabled: true).map { |item| item["id"] }
    @user.custom_fields["westan_vip_nickname_effect_color"] = "azul"
    assert_equal "azul", P.selection(@user)[:nickname_effect_color]
    assert_equal "#2563EB", P.payload(@user)[:nickname_effect_color]
    @user.custom_fields["westan_vip_nickname_effect_color"] = "off"
    assert_equal "", P.payload(@user)[:nickname_effect_color]
    SiteSetting.westan_vip_painel_purple_colors_json = "não é json"
    assert_equal [], P.effect_colors
  end
  def test_effect_color_is_hidden_when_access_ends
    SiteSetting.westan_vip_painel_purple_launched = true
    SiteSetting.westan_vip_painel_purple_colors_json = '[{"id":"azul","color":"#2563EB"}]'
    group("vip")
    @user.custom_fields["westan_vip_nickname_effect_color"] = "azul"
    assert_equal "", P.payload(@user)[:nickname_effect_color]
  end
  def test_effect_is_hidden_when_access_ends
    SiteSetting.westan_vip_painel_purple_launched = true
    group("vip")
    @user.custom_fields["westan_vip_nickname_effect"] = "slant"
    assert_equal "none", P.payload(@user)[:nickname_effect]
  end
  def test_ordinary_member_has_no_access
    refute P.can_use?(@user)
    assert_nil P.payload(@user)
    assert_raises(Discourse::InvalidAccess) { C.assign!(@user, "dourado") }
  end
  def test_redeemed_vip_has_color_but_no_premium_effects_even_with_old_fields
    group("vip")
    @user.custom_fields.merge!("westan_vip_theme_id" => "gaga", "westan_vip_custom_title" => "Old title", "westan_vip_verified_enabled" => "true")
    C.assign!(@user, "dourado")
    data = P.payload(@user)
    assert P.can_use?(@user)
    refute P.premium?(@user)
    refute data[:verified]
    refute data[:badge_enabled]
    assert_nil data[:theme]
    assert_equal "", data[:custom_title]
    assert_equal "#D97706", data[:nickname_style][:from]
  end
  def test_paid_member_can_use_custom_badge_and_disable_seal
    group("vip_elegivel")
    @user.custom_fields.merge!("westan_vip_theme_id" => "custom", "westan_vip_custom_logo_url" => "https://example.org/a.png", "westan_vip_custom_background_url" => "https://example.org/b.gif")
    assert P.payload(@user)[:verified]
    assert_equal "custom", P.payload(@user)[:theme]["id"]
    @user.custom_fields["westan_vip_verified_enabled"] = "false"
    refute P.payload(@user)[:verified]
  end
  def test_revocation_hides_effects_without_deleting_saved_preferences
    group("vip_elegivel")
    @user.custom_fields["westan_vip_custom_title"] = "Remember me"
    @user.groups.clear
    assert_nil P.payload(@user)
    assert_equal "Remember me", @user.custom_fields["westan_vip_custom_title"]
  end
  def test_custom_badge_accepts_background_without_logo
    group("vip_elegivel")
    @user.custom_fields.merge!("westan_vip_theme_id" => "custom", "westan_vip_custom_background_url" => "https://example.org/bg.png")
    assert_equal "custom", P.payload(@user)[:theme]["id"]
    assert_equal "", P.payload(@user)[:theme]["logoUrl"]
    @user.custom_fields.delete("westan_vip_custom_background_url")
    assert_nil P.payload(@user)[:theme]
  end
  def test_preserves_user_field_color_and_legacy_style
    group("vip")
    @user.custom_fields["user_field_6"] = " Dourado "
    assert_equal "dourado", C.selected(@user)
    @user.custom_fields.delete("user_field_6")
    @user.custom_fields["westan_vip_nickname_style_id"] = "orchid"
    assert_equal "#EC4899", C.style(@user)[:from]
    C.assign!(@user, "")
    assert_nil C.style(@user)
  end
  def test_rejects_arbitrary_color_values
    group("vip")
    assert_raises(Discourse::InvalidParameters) { C.assign!(@user, "url(javascript:alert(1))") }
  end
  def test_options_only_use_original_field_not_palette_or_saved_values
    group("vip")
    UserField.values = ["red", "Blark", " red ", "", nil]
    @user.custom_fields["user_field_6"] = "dourado"
    assert_equal ["red", "blark"], C.options(@user).map { |item| item[:value] }
    assert_equal ["red", "Blark"], C.options(@user).map { |item| item[:name] }
    assert_equal "dourado", @user.custom_fields["user_field_6"]
    assert_raises(Discourse::InvalidParameters) { C.assign!(@user, "dourado") }
    assert_raises(Discourse::InvalidParameters) { C.assign!(@user, "legacy-orchid") }
    C.assign!(@user, "Blark")
    assert_equal "blark", @user.custom_fields["user_field_6"]
  end
  def test_missing_or_empty_field_does_not_offer_created_colors
    [nil, []].each do |values|
      UserField.values = values
      assert_empty C.options(@user)
    end
  end
  def test_accepts_group_ids_and_handles_plugin_disabled
    group("vip_elegivel")
    SiteSetting.westan_vip_painel_premium_group = "20"
    assert P.premium?(@user)
    SiteSetting.westan_vip_painel_enabled = false
    assert_nil P.payload(@user)
    assert_nil C.selected(@user)
  end
  def test_url_validation
    ["http://example.org/a.png", "javascript:alert(1)", "https://user:pass@example.org/a.png", "not a URL"].each { |url| assert_equal "", P.media_url(url) }
    assert_equal "https://example.org/a.png", P.media_url("https://example.org/a.png")
  end
  def test_public_and_private_custom_badges
    group("vip_elegivel")
    other = OpenStruct.new(id: 99, username: "Serena", name: "Serena", groups: [OpenStruct.new(name: "vip_elegivel", id: 20)], custom_fields: { "westan_vip_theme_id" => "community-12" })
    @user.custom_fields.merge!(
      "westan_vip_theme_id" => "custom",
      "westan_vip_custom_background_url" => "https://example.org/bg.png",
      "westan_vip_custom_badge_name" => "Chromatica",
      "westan_vip_custom_badge_public" => "false"
    )
    P.sync_public_badge!(@user)
    assert_empty P.public_badges
    assert_equal "Chromatica", P.payload(@user)[:theme]["name"]
    assert_nil P.payload(other)[:theme]

    @user.custom_fields["westan_vip_custom_badge_public"] = "true"
    P.sync_public_badge!(@user)
    assert_equal 1, P.public_badges.length
    assert_empty P.public_badges(exclude_creator_id: @user.id)
    assert_equal "community-12", P.payload(other)[:theme]["id"]
    assert_equal "Chromatica", P.payload(other)[:theme]["name"]
    assert_equal true, P.payload(other)[:theme]["isCommunity"]

    @user.custom_fields["westan_vip_custom_badge_public"] = "false"
    P.sync_public_badge!(@user)
    assert_empty P.public_badges
    assert_nil P.payload(other)[:theme]
    assert_equal "custom", P.payload(@user)[:theme]["id"]
  end
end
