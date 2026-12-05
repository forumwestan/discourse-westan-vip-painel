export default function () {
  this.route("westan-vip-painel", { path: "/vip-painel" });
  this.route("westan-shop", { path: "/shop" });
  this.route("westan-vip-painel-admin", { path: "/admin/plugins/westan-vip-painel" });
  this.route("westan-vip-painel-livepix", {
    path: "/admin/plugins/westan-vip-painel/livepix",
  });
}
