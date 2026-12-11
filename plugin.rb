# frozen_string_literal: true

# name: discourse-westan-vip-painel
# about: Ajustes do Premium: cores, selo, títulos, badges personalizados e assinatura pelo LivePix
# meta_topic_id: 0
# version: 0.4.1
# authors: Westan
# url: https://github.com/forumwestan/discourse-westan-vip-painel
# required_version: 3.2.0

enabled_site_setting :westan_vip_painel_enabled

register_asset "stylesheets/westan-vip-painel/painel.scss"
register_asset "stylesheets/westan-vip-painel/premium.scss"
register_asset "stylesheets/westan-vip-painel/livepix-admin.scss"

register_svg_icon "crown"
register_svg_icon "bolt"
register_svg_icon "check"
register_svg_icon "xmark"
register_svg_icon "plus"
register_svg_icon "trash-can"

module ::WestanVipPainel
  PLUGIN_NAME = "discourse-westan-vip-painel"

  CUSTOM_FIELDS = {
    theme_id: "westan_vip_theme_id",
    nickname_style_id: "westan_vip_nickname_style_id",
    nickname_color: "westan_vip_nickname_color",
    badge_enabled: "westan_vip_badge_enabled",
    custom_card_enabled: "westan_vip_custom_card_enabled",
    verified_enabled: "westan_vip_verified_enabled",
    custom_logo_url: "westan_vip_custom_logo_url",
    custom_background_url: "westan_vip_custom_background_url",
    custom_badge_name: "westan_vip_custom_badge_name",
    custom_badge_public: "westan_vip_custom_badge_public",
    custom_title: "westan_vip_custom_title",
    nickname_effect: "westan_vip_nickname_effect",
    nickname_effect_color: "westan_vip_nickname_effect_color"
  }.freeze

  # Período no fórum (URL do checkout) => recorrência na API do LivePix.
  LIVEPIX_RECURRENCES = {
    "mensal" => "monthly",
    "trimestral" => "quarterly",
    "semestral" => "semiannual",
    "anual" => "yearly",
  }.freeze

  def self.vip_member?(user)
    Preferences.can_use?(user)
  end

  def self.post_render_payload(user)
    Preferences.payload(user)
  end
end

require_relative "lib/westan_vip_painel/engine"
require_relative "lib/westan_vip_painel/preferences"
require_relative "lib/westan_vip_painel/colors"
require_relative "lib/westan_vip_painel/livepix_access"

after_initialize do
  require_relative "app/controllers/westan_vip_painel/painel_controller"
  require_relative "lib/westan_vip_painel/badge_image"
  require_relative "lib/westan_vip_painel/livepix_client"
  require_relative "app/models/westan_vip_painel/livepix_subscription"
  require_relative "app/services/westan_vip_painel/livepix_membership"
  require_relative "app/services/westan_vip_painel/livepix_checkout"
  require_relative "app/services/westan_vip_painel/livepix_sync"
  require_relative "app/jobs/regular/westan_vip_painel_livepix_process_webhook"
  require_relative "app/jobs/scheduled/westan_vip_painel_livepix_sync"
  require_relative "app/controllers/westan_vip_painel/livepix_checkout_controller"
  require_relative "app/controllers/westan_vip_painel/livepix_webhooks_controller"
  require_relative "app/controllers/westan_vip_painel/livepix_admin_controller"

  add_to_serializer(:post, :westan_vip_painel) do
    WestanVipPainel.post_render_payload(object.user)
  end

  add_to_serializer(:post, :user_vip_color) { WestanVipPainel::Colors.selected(object.user) }
  %i[user user_card].each do |serializer|
    add_to_serializer(serializer, :user_vip_color) { WestanVipPainel::Colors.selected(object) }
    add_to_serializer(serializer, :westan_vip_painel) { WestanVipPainel::Preferences.payload(object) }
  end

  WestanVipPainel::Engine.routes.draw do
    get   "/"            => "painel#show"
    patch "/"            => "painel#update"
    get   "/post-users"  => "painel#post_users"
    get   "/admin/catalog" => "painel#admin_catalog"
    patch "/admin/catalog" => "painel#admin_update_catalog"
  end

  Discourse::Application.routes.prepend do
    get   "/westan/vip-painel"            => "westan_vip_painel/painel#show"
    patch "/westan/vip-painel"            => "westan_vip_painel/painel#update"
    get   "/westan/vip-painel/post-users" => "westan_vip_painel/painel#post_users"
    get   "/westan/vip-painel/admin/catalog" => "westan_vip_painel/painel#admin_catalog"
    patch "/westan/vip-painel/admin/catalog" => "westan_vip_painel/painel#admin_update_catalog"

    get "/westan/vip-painel/livepix/assinar/:plano" => "westan_vip_painel/livepix_checkout#start",
        :constraints => { plano: /mensal|trimestral|semestral|anual/ }
    get "/westan/vip-painel/livepix/retorno" => "westan_vip_painel/livepix_checkout#back"
    post "/westan/vip-painel/livepix/webhooks/:token" => "westan_vip_painel/livepix_webhooks#receive"
    get "/westan/vip-painel/livepix/admin/status" => "westan_vip_painel/livepix_admin#status"
    post "/westan/vip-painel/livepix/admin/webhook" => "westan_vip_painel/livepix_admin#register_webhook"
    post "/westan/vip-painel/livepix/admin/sync" => "westan_vip_painel/livepix_admin#sync"
  end

  Discourse::Application.routes.append do
    get "/vip-painel" => "list#latest"
    get "/vip-painel/*path" => "list#latest"
    get "/shop" => "list#latest"
    get "/shop/*path" => "list#latest"
    get "/admin/plugins/westan-vip-painel" => "list#latest"
    get "/admin/plugins/westan-vip-painel/livepix" => "list#latest"
  end

  WestanVipPainel::CUSTOM_FIELDS.values.each do |field|
    User.register_custom_field_type(field, :text)
    DiscoursePluginRegistry.serialized_current_user_fields << field
  end

  add_to_serializer(:current_user, :westan_vip_painel_can_use) do
    WestanVipPainel::Preferences.can_use?(object)
  end
  add_to_serializer(:current_user, :westan_vip_painel_premium) do
    WestanVipPainel::Preferences.premium?(object)
  end
  add_to_serializer(:current_user, :westan_vip_painel_purple) do
    WestanVipPainel::Preferences.purple?(object)
  end
end
