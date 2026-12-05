import Component from "@glimmer/component";
import { tracked } from "@glimmer/tracking";
import { fn } from "@ember/helper";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { ajax } from "discourse/lib/ajax";
import { popupAjaxError } from "discourse/lib/ajax-error";

function formatDate(value) {
  if (!value) {
    return "—";
  }
  return new Date(value).toLocaleString("pt-BR", {
    dateStyle: "short",
    timeStyle: "short",
  });
}

export default class WestanVipPainelLivepixAdmin extends Component {
  @tracked status = this.args.model;
  @tracked message = "";
  @tracked busy = false;

  get checkoutLinks() {
    return Object.entries(this.status.checkout_urls || {}).map(
      ([plano, url]) => ({ plano, url })
    );
  }

  get subscriptions() {
    return (this.status.subscriptions || []).map((item) => ({
      ...item,
      accessLabel: formatDate(item.access_until),
      renewLabel: formatDate(item.renew_at),
    }));
  }

  async reload() {
    this.status = await ajax("/westan/vip-painel/livepix/admin/status.json");
  }

  @action
  async copy(text) {
    await navigator.clipboard?.writeText(text);
    this.message = "Copiado.";
  }

  @action
  async registerWebhook() {
    this.busy = true;
    try {
      await ajax("/westan/vip-painel/livepix/admin/webhook.json", { type: "POST" });
      this.message = "Webhook cadastrado no LivePix.";
      await this.reload();
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.busy = false;
    }
  }

  @action
  async sync() {
    this.busy = true;
    try {
      await ajax("/westan/vip-painel/livepix/admin/sync.json", { type: "POST" });
      this.message = "Sincronização agendada. Recarregue em alguns segundos.";
    } catch (error) {
      popupAjaxError(error);
    } finally {
      this.busy = false;
    }
  }

  <template>
    <section class="westan-livepix-admin">
      <h1>Assinaturas LivePix</h1>

      {{#if this.message}}
        <p class="westan-livepix-admin__message">{{this.message}}</p>
      {{/if}}

      <h2>Conexão</h2>
      <ul>
        <li>Plugin ativo: {{if this.status.enabled "sim" "não"}}</li>
        <li>Credenciais preenchidas: {{if this.status.configured "sim" "não"}}</li>
        {{#if this.status.configured}}
          <li>API respondendo:
            {{if this.status.api_ok "sim" this.status.api_error}}</li>
        {{/if}}
        <li>Grupo VIP: {{this.status.group}}</li>
        <li>Plano usado no checkout: {{if this.status.plan_id this.status.plan_id "nenhum — preencha westan vip painel livepix plan id"}}</li>
      </ul>

      <h2>Webhook</h2>
      <p>URL que o LivePix chama a cada pagamento ou cancelamento:</p>
      <p>
        <code>{{this.status.webhook_url}}</code>
        <button
          type="button"
          class="btn btn-small"
          {{on "click" (fn this.copy this.status.webhook_url)}}
        >Copiar</button>
      </p>
      {{#if this.status.webhook_registered}}
        <p>Cadastrado no LivePix.</p>
      {{else}}
        {{#if this.status.webhooks_error}}
          <p>Não foi possível conferir no LivePix: {{this.status.webhooks_error}}</p>
        {{else if this.status.configured}}
          <p>Ainda não cadastrado no LivePix.</p>
        {{/if}}
        <button
          type="button"
          class="btn btn-primary"
          disabled={{this.busy}}
          {{on "click" this.registerWebhook}}
        >Cadastrar webhook no LivePix</button>
      {{/if}}

      {{#if this.status.plans}}
        <h2>Planos no LivePix</h2>
        <table class="westan-livepix-admin__table">
          <thead><tr><th>ID</th><th>Nome</th><th>Valor</th></tr></thead>
          <tbody>
            {{#each this.status.plans as |plan|}}
              <tr>
                <td><code>{{plan.id}}</code></td>
                <td>{{plan.name}}</td>
                <td>{{plan.amount}} {{plan.currency}}</td>
              </tr>
            {{/each}}
          </tbody>
        </table>
      {{/if}}

      <h2>Links de checkout</h2>
      <ul>
        {{#each this.checkoutLinks as |link|}}
          <li>{{link.plano}}: <code>{{link.url}}</code></li>
        {{/each}}
      </ul>

      <h2>Assinaturas recentes</h2>
      <button
        type="button"
        class="btn"
        disabled={{this.busy}}
        {{on "click" this.sync}}
      >Sincronizar agora</button>
      <table class="westan-livepix-admin__table">
        <thead>
          <tr>
            <th>Membro</th><th>Plano</th><th>Status</th><th>LivePix</th>
            <th>Renova</th><th>Acesso até</th><th>No grupo</th>
          </tr>
        </thead>
        <tbody>
          {{#each this.subscriptions as |sub|}}
            <tr>
              <td>{{sub.username}}</td>
              <td>{{sub.plano}}</td>
              <td>{{sub.status}}</td>
              <td>{{sub.remote_status}}</td>
              <td>{{sub.renewLabel}}</td>
              <td>{{sub.accessLabel}}</td>
              <td>{{if sub.granted "sim" "não"}}</td>
            </tr>
          {{else}}
            <tr><td colspan="7">Nenhuma assinatura ainda.</td></tr>
          {{/each}}
        </tbody>
      </table>
    </section>
  </template>
}
