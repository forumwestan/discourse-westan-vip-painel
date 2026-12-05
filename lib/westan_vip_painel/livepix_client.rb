# frozen_string_literal: true

module WestanVipPainel
  # Cliente da API v2 do LivePix (OAuth2 client credentials).
  class LivepixClient
    class Error < StandardError
      attr_reader :status

      def initialize(message, status: nil)
        super(message)
        @status = status
      end
    end

    class NotConfigured < Error; end
    class NotFound < Error; end

    SCOPES = %w[subscriptions:read subscriptions:write subscription-plans:read webhooks].freeze
    PAGE_SIZE = 100
    MAX_PAGES = 20

    def self.configured?
      SiteSetting.westan_vip_painel_livepix_client_id.present? &&
        SiteSetting.westan_vip_painel_livepix_client_secret.present?
    end

    def initialize(
      client_id: SiteSetting.westan_vip_painel_livepix_client_id,
      client_secret: SiteSetting.westan_vip_painel_livepix_client_secret
    )
      @client_id = client_id.to_s.strip
      @client_secret = client_secret.to_s.strip
      raise NotConfigured.new("LivePix: client id/secret não configurados") if @client_id.blank? || @client_secret.blank?
    end

    def subscription(id)
      get("/v2/subscriptions/#{CGI.escape(id.to_s)}")["data"]
    end

    def subscriptions(status: nil)
      results = []
      1.upto(MAX_PAGES) do |page|
        params = { page: page, limit: PAGE_SIZE }
        params[:status] = status if status
        batch = Array(get("/v2/subscriptions", params)["data"])
        results.concat(batch)
        break if batch.size < PAGE_SIZE
      end
      results
    end

    def create_subscription(plan_id:, recurrence:, username:, email:, redirect_url:)
      post(
        "/v2/subscriptions",
        {
          planId: plan_id,
          recurrence: recurrence,
          subscriber: { username: username, email: email },
          redirectUrl: redirect_url,
        },
      )["data"]
    end

    def plans
      Array(get("/v2/subscriptions/plans")["data"])
    end

    def webhooks
      Array(get("/v2/webhooks")["data"])
    end

    def create_webhook(url)
      post("/v2/webhooks", { url: url })["data"]
    end

    def access_token
      cached = Discourse.redis.get(token_cache_key)
      return cached if cached.present?

      response =
        connection(SiteSetting.westan_vip_painel_livepix_oauth_url).post("/oauth2/token") do |req|
          req.headers["Content-Type"] = "application/x-www-form-urlencoded"
          req.body =
            URI.encode_www_form(
              grant_type: "client_credentials",
              client_id: @client_id,
              client_secret: @client_secret,
              scope: SCOPES.join(" "),
            )
        end
      body = parse(response)
      unless response.status == 200 && body["access_token"].present?
        raise Error.new("LivePix OAuth recusou as credenciais (HTTP #{response.status})", status: response.status)
      end

      ttl = [body["expires_in"].to_i - 60, 60].max
      Discourse.redis.setex(token_cache_key, ttl, body["access_token"])
      body["access_token"]
    end

    def forget_token!
      Discourse.redis.del(token_cache_key)
    end

    private

    def get(path, params = {})
      request(:get, path, params: params)
    end

    def post(path, body)
      request(:post, path, body: body)
    end

    def request(method, path, params: nil, body: nil, retried: false)
      response =
        connection(SiteSetting.westan_vip_painel_livepix_api_url).public_send(method, path) do |req|
          req.headers["Authorization"] = "Bearer #{access_token}"
          req.headers["Accept"] = "application/json"
          req.params.update(params) if params
          if body
            req.headers["Content-Type"] = "application/json"
            req.body = body.to_json
          end
        end

      if response.status == 401 && !retried
        forget_token!
        return request(method, path, params: params, body: body, retried: true)
      end
      raise NotFound.new("LivePix: #{path} não encontrado", status: 404) if response.status == 404
      unless (200..299).cover?(response.status)
        detail = rate_limit_detail(response) if response.status == 429
        raise Error.new(
          "LivePix: HTTP #{response.status} em #{method.upcase} #{path}#{detail}",
          status: response.status,
        )
      end

      parse(response)
    end

    # Inclui os headers de rate limit no erro, para entender um 429 pelo log.
    def rate_limit_detail(response)
      headers = response.headers || {}
      parts = {
        "limite" => headers["x-ratelimit-limit"],
        "restantes" => headers["x-ratelimit-remaining"],
        "reset" => headers["x-ratelimit-reset"],
        "retry-after" => headers["retry-after"],
      }.compact
      return "" if parts.empty?
      " (#{parts.map { |key, value| "#{key} #{value.to_s.first(20)}" }.join(", ")})"
    end

    def parse(response)
      return {} if response.body.blank?
      JSON.parse(response.body)
    rescue JSON::ParserError
      raise Error.new("LivePix: resposta inválida", status: response.status)
    end

    def connection(base)
      Faraday.new(url: base) do |conn|
        conn.options.timeout = 15
        conn.options.open_timeout = 5
        conn.adapter Faraday.default_adapter
      end
    end

    def token_cache_key
      "westan_vip_painel_livepix_token:#{Digest::SHA256.hexdigest("#{@client_id}:#{@client_secret}")[0, 16]}"
    end
  end
end
