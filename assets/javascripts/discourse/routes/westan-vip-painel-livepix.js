import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";

export default class WestanVipPainelLivepixRoute extends DiscourseRoute {
  @service router;

  beforeModel() {
    if (!this.currentUser?.admin) {
      this.router.transitionTo("discovery.latest");
    }
  }

  model() {
    return ajax("/westan/vip-painel/livepix/admin/status.json");
  }
}
