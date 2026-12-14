(() => {
  const navItems = document.querySelectorAll(".nav-item");
  const panels = document.querySelectorAll(".view-panel");
  const titles = {
    overview: ["Good to have you here.", "Your business at a glance. Track orders, understand your earnings and keep growing."],
    sales: ["Sales & earnings", "Understand what you have sold and how each transaction contributes to your earnings."],
    payouts: ["Your payouts", "Follow your 15th and month-end payout projections, approvals and payment history."],
    orders: ["Orders & fulfilment", "Manage your assigned products from payment confirmation through delivery or collection."],
    products: ["Products & inventory", "Manage your listings, stock levels and product approval status."],
    performance: ["Your performance", "Understand product discovery, sales trends and customer activity."]
  };
  function showView(view) {
    navItems.forEach(button => button.classList.toggle("active", button.dataset.view === view));
    panels.forEach(panel => panel.classList.toggle("active", panel.id === "view-" + view));
    document.getElementById("currentCrumb").textContent = view === "overview" ? "Overview" : titles[view][0];
    document.getElementById("pageTitle").textContent = titles[view][0];
    document.getElementById("pageSubtitle").textContent = titles[view][1];
    document.getElementById("sidebar").classList.remove("open");
    window.scrollTo({top: 0, behavior: "smooth"});
  }
  navItems.forEach(button => button.addEventListener("click", () => showView(button.dataset.view)));
  document.querySelectorAll("[data-go]").forEach(button => button.addEventListener("click", () => showView(button.dataset.go)));
  document.getElementById("mobileMenu").addEventListener("click", () => document.getElementById("sidebar").classList.toggle("open"));
})();