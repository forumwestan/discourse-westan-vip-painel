# frozen_string_literal: true

require "time"

module WestanVipPainel
  # Regras puras (sem banco) para decidir até quando a assinatura dá acesso.
  module LivepixAccess
    DAY = 86_400

    module_function

    # O LivePix devolve o status capitalizado ("Active", "Cancelled"); o fórum compara em minúsculas.
    def normalize_status(status)
      value = status.to_s.strip.downcase
      value == "canceled" ? "cancelled" : value
    end

    # status: status remoto do LivePix (active, pending, cancelled), em qualquer caixa.
    # renew_at: próxima renovação informada pelo LivePix (fim do período pago).
    # previous: acesso já concedido antes desta leitura.
    def access_until(status:, renew_at:, previous:, grace_days:, now:, cancel_immediately: false)
      grace = grace_days.to_i * DAY
      case normalize_status(status)
      when "active"
        renew_at ? renew_at + grace : [previous, now + grace].compact.max
      when "cancelled"
        return now if cancel_immediately
        # Cancelada: fica até o fim do período pago, sem tolerância e sem estender.
        [renew_at, previous].compact.min || now
      else
        previous
      end
    end

    def local_status(remote_status, current)
      case normalize_status(remote_status)
      when "active" then "active"
      when "cancelled" then "cancelled"
      else current
      end
    end

    def parse_time(value)
      return nil if value.nil? || value.to_s.strip.empty?
      return value if value.respond_to?(:to_time) && !value.is_a?(String)
      Time.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end

    # overrides: ["anual=abc", "mensal=def"]
    def plan_id_for(plano, default:, overrides:)
      Array(overrides).each do |entry|
        key, value = entry.to_s.split("=", 2).map { |part| part.to_s.strip }
        return value if key&.downcase == plano.to_s && value && !value.empty?
      end
      value = default.to_s.strip
      value.empty? ? nil : value
    end

    def same_username?(a, b)
      return false if a.nil? || b.nil?
      a.to_s.strip.delete_prefix("@").casecmp?(b.to_s.strip.delete_prefix("@"))
    end
  end
end
