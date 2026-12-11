# frozen_string_literal: true

require "uri"

module WestanVipPainel
  module Preferences
    PUBLIC_BADGES_KEY = "public_badges"
    NICKNAME_EFFECTS = %w[none puff slant spin].freeze

    def self.in_group?(user, setting)
      return false unless user
      value = setting.to_s.strip.delete_prefix("@").downcase
      user.groups.any? { |group| value == group.name.downcase || value == group.id.to_s }
    end

    def self.premium?(user)
      SiteSetting.westan_vip_painel_enabled && in_group?(user, SiteSetting.westan_vip_painel_premium_group)
    end

    # Premium Purple: nickname animado. É um grupo à parte; não libera as opções do Premium.
    # Antes do lançamento, só administradores têm acesso.
    def self.purple?(user)
      return false unless SiteSetting.westan_vip_painel_enabled && user
      return true if user.admin
      SiteSetting.westan_vip_painel_purple_launched &&
        in_group?(user, SiteSetting.westan_vip_painel_purple_group)
    end

    def self.can_use?(user)
      SiteSetting.westan_vip_painel_enabled &&
        (premium?(user) || purple?(user) || in_group?(user, SiteSetting.westan_vip_painel_group))
    end

    def self.nickname_effect(user)
      return "none" unless purple?(user)
      value = user.custom_fields[CUSTOM_FIELDS[:nickname_effect]].to_s
      NICKNAME_EFFECTS.include?(value) ? value : "none"
    end

    HEX6 = /\A#[0-9a-fA-F]{6}\z/

    # Cores do nickname animado, definidas pelo admin. O membro guarda o id; a cor sai do catálogo,
    # então mudar o tom no admin muda para todos que escolheram aquela opção.
    def self.effect_colors(include_disabled: false)
      raw = JSON.parse(SiteSetting.westan_vip_painel_purple_colors_json.to_s)
      return [] unless raw.is_a?(Array)
      raw.filter_map do |item|
        next unless item.is_a?(Hash) && item["id"].to_s.strip.present? && item["color"].to_s.match?(HEX6)
        enabled = item["enabled"] != false
        next if !enabled && !include_disabled
        { "id" => item["id"].to_s.strip, "name" => item["name"].to_s.strip.presence || item["id"].to_s.strip,
          "color" => item["color"].upcase, "enabled" => enabled }
      end
    rescue JSON::ParserError
      []
    end

    def self.nickname_effect_color_id(user)
      return "" unless purple?(user)
      id = user.custom_fields[CUSTOM_FIELDS[:nickname_effect_color]].to_s
      effect_colors.any? { |item| item["id"] == id } ? id : ""
    end

    # Vazio quer dizer a cor própria de cada estilo.
    def self.nickname_effect_color(user)
      id = nickname_effect_color_id(user)
      id.empty? ? "" : effect_colors.find { |item| item["id"] == id }["color"]
    end

    def self.colors_available?
      SiteSetting.westan_vip_painel_enabled
    end

    def self.media_url(value)
      value = value.to_s.strip
      return "" if value.empty? || value.length > 2_000
      uri = URI.parse(value)
      uri.is_a?(URI::HTTPS) && uri.host.present? && uri.userinfo.nil? ? value : ""
    rescue URI::InvalidURIError
      ""
    end

    def self.color(value, fallback)
      value.to_s.match?(/\A#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})\z/) ? value : fallback
    end

    def self.themes
      raw = JSON.parse(SiteSetting.westan_vip_painel_themes_json.to_s)
      return [] unless raw.is_a?(Array)
      raw.filter_map do |theme|
        next unless theme.is_a?(Hash) && theme["enabled"] != false
        next if theme["id"].to_s.blank? || %w[none custom].include?(theme["id"])
        theme.merge(
          "logoUrl" => media_url(theme["logoUrl"]),
          "badgeBackgroundUrl" => media_url(theme["badgeBackgroundUrl"]),
          "badgeBackgroundIsVideo" => theme["badgeBackgroundUrl"].to_s.match?(/\.(mp4|webm|ogg)(\?|#|\z)/i)
        )
      end
    rescue JSON::ParserError
      []
    end

    def self.public_badges_store
      return {} unless defined?(::PluginStore)
      raw = ::PluginStore.get(WestanVipPainel::PLUGIN_NAME, PUBLIC_BADGES_KEY)
      raw.is_a?(Hash) ? raw : {}
    end

    def self.public_badges(exclude_creator_id: nil)
      public_badges_store.values.filter_map do |entry|
        next unless entry.is_a?(Hash)
        creator_id = entry["creatorId"].to_i
        next if creator_id <= 0
        next if exclude_creator_id && creator_id == exclude_creator_id.to_i
        bg_url = media_url(entry["badgeBackgroundUrl"])
        next if bg_url.blank?
        creator_username = entry["creatorUsername"].to_s.strip
        {
          "id" => "community-#{creator_id}",
          "name" => entry["name"].to_s.strip.presence || (creator_username.present? ? "Badge de #{creator_username}" : "Badge da comunidade"),
          "creatorId" => creator_id,
          "creatorUsername" => creator_username,
          "logoUrl" => media_url(entry["logoUrl"]),
          "badgeBackgroundUrl" => bg_url,
          "badgeBackgroundIsVideo" => bg_url.match?(/\.(mp4|webm|ogg)(\?|#|\z)/i),
          "isCommunity" => true,
          "updatedAt" => entry["updatedAt"].to_i
        }
      end.sort_by { |item| -item["updatedAt"] }
    end

    def self.all_themes
      themes + public_badges
    end

    def self.sync_public_badge!(user)
      return unless defined?(::PluginStore) && user
      sel = selection(user)
      write = lambda do
        store = public_badges_store.dup
        key = user.id.to_s
        if premium?(user) && sel[:custom_badge_public] && sel[:custom_background_url].present?
          store[key] = {
            "id" => "community-#{user.id}",
            "creatorId" => user.id,
            "creatorUsername" => user.username.to_s,
            "name" => sel[:custom_badge_name].presence || "Badge de #{user.username}",
            "logoUrl" => sel[:custom_logo_url],
            "badgeBackgroundUrl" => sel[:custom_background_url],
            "badgeBackgroundIsVideo" => false,
            "updatedAt" => Time.now.to_i
          }
        else
          store.delete(key)
        end
        ::PluginStore.set(WestanVipPainel::PLUGIN_NAME, PUBLIC_BADGES_KEY, store)
      end

      if defined?(::DistributedMutex)
        ::DistributedMutex.synchronize("westan-vip-public-badges", &write)
      else
        write.call
      end
    end

    def self.selection(user)
      fields = CUSTOM_FIELDS
      premium = premium?(user)
      {
        theme_id: premium ? user.custom_fields[fields[:theme_id]].presence || "none" : "none",
        nickname_color: colors_available? ? Colors.selected(user).to_s : "",
        verified_enabled: premium && user.custom_fields[fields[:verified_enabled]] != "false",
        badge_enabled: premium && user.custom_fields[fields[:badge_enabled]] != "false",
        custom_card_enabled: premium && user.custom_fields[fields[:custom_card_enabled]] != "false",
        custom_title: premium ? user.custom_fields[fields[:custom_title]].to_s : "",
        custom_logo_url: premium ? media_url(user.custom_fields[fields[:custom_logo_url]]) : "",
        custom_background_url: premium ? media_url(user.custom_fields[fields[:custom_background_url]]) : "",
        custom_badge_name: premium ? user.custom_fields[fields[:custom_badge_name]].to_s : "",
        custom_badge_public: premium && user.custom_fields[fields[:custom_badge_public]] == "true",
        nickname_effect: nickname_effect(user),
        nickname_effect_color: nickname_effect_color_id(user)
      }
    end

    def self.theme(user, selection)
      return nil unless premium?(user) && selection[:badge_enabled]
      if selection[:theme_id] == "custom"
        return nil if selection[:custom_background_url].blank?
        { "id" => "custom", "name" => selection[:custom_badge_name].presence || "Meu badge",
          "logoUrl" => selection[:custom_logo_url],
          "badgeBackgroundUrl" => selection[:custom_background_url], "badgeBackgroundIsVideo" => false }
      else
        all_themes.find { |item| item["id"] == selection[:theme_id] }
      end
    end

    def self.payload(user)
      return nil unless can_use?(user)
      selected = selection(user)
      { id: user.id, username: user.username, name: user.name.presence || user.username,
        verified: selected[:verified_enabled], custom_title: selected[:custom_title],
        badge_enabled: selected[:badge_enabled], custom_card_enabled: selected[:custom_card_enabled],
        nickname_style: colors_available? ? Colors.style(user) : nil,
        nickname_color: selected[:nickname_color], theme: theme(user, selected),
        nickname_effect: selected[:nickname_effect],
        nickname_effect_color: nickname_effect_color(user) }
    end
  end
end
