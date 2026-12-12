// Adapt the B-READY component data to the reusable sunburst input.
(() => {
  const {components, economies} = JSON.parse(document.getElementById("wheel-data").textContent);
  const get = id => document.getElementById("wheel-" + id);
  const tooltip = get("tooltip");
  const country = get("economy");
  const weightMode = get("weights");
  const colourMode = get("colour");
  const title = get("title");
  const rows = get("rows");
  const number = new Intl.NumberFormat("en-GB", {maximumFractionDigits: 2});
  const percent = (weight, total) => total > 0 ? number.format(100 * weight / total) + "%" : "—";
  const paths = components.map(row => [
    {id: row.topic, label: row.topic_name, shortLabel: row.topic_short},
    {id: String(row.pillar), label: row.pillar_label, shortLabel: row.pillar_short},
    {id: row.category_id, label: row.category_name},
    {id: row.subcategory_id, label: row.subcategory_name},
    {id: row.indicator_id, label: row.indicator_name},
    {id: row.subindicator_id, label: row.subindicator_id}
  ]);
  const formatScore = score => score == null ? "—" : score.toFixed(2);
  let selected, economy;

  function showBranch(node, root) {
    selected = node;
    title.textContent = node.label;
    const parents = [];
    for (let parent = node.parent; parent && parent !== root; parent = parent.parent) {
      parents.unshift(parent.label);
    }
    get("path").textContent = parents.join(" › ");
    if (node === root) {
      get("detail").textContent = economy ?
        "Overall score " + formatScore(economy.overall) + " / 100" : "Select an economy to see its overall score.";
    } else {
      get("detail").textContent = number.format(node.weight) + " points · " +
        percent(node.weight, root.weight) + " weight · " +
        percent(node.weight, 3000) + " of overall scale" +
        (node.score === null ? "" : " · Score " + formatScore(node.score));
    }
    get("up").disabled = !node.parent;
    get("reset").disabled = node === root;
    get("list").hidden = node.children.length === 0;
    rows.replaceChildren();
    for (const entry of node.children) {
      const row = rows.insertRow();
      const button = document.createElement("button");
      button.textContent = entry.label;
      button.type = "button";
      button.addEventListener("click", () => {
        wheel.focus(entry);
        title.focus({preventScroll: true});
      });
      row.insertCell().append(button);
      row.insertCell().textContent = percent(entry.weight, node.weight);
      row.insertCell().textContent = formatScore(entry.score);
    }
  }

  function showHover(node, event) {
    tooltip.hidden = !node;
    if (!node) return;
    const label = document.createElement("strong");
    label.textContent = node.label;
    const score = node.score === null ? "" : " · Score " + formatScore(node.score);
    const description = node === wheel.root ?
      (economy ? "Overall score " + formatScore(economy.overall) + " / 100" : "Select an economy") :
      percent(node.weight, wheel.root.weight) + " weight · " + number.format(node.weight) + " points" + score;
    tooltip.replaceChildren(label, description);
    tooltip.style.left = Math.max(8, Math.min(event.clientX + 14,
      window.innerWidth - tooltip.offsetWidth - 8)) + "px";
    tooltip.style.top = Math.max(8, Math.min(event.clientY + 14,
      window.innerHeight - tooltip.offsetHeight - 8)) + "px";
  }

  const wheel = window.createSunburst({
    canvas: document.getElementById("weight-wheel"), onFocus: showBranch, onHover: showHover,
    centerLabel: (node, root) => node === root ?
      {value: formatScore(economy?.overall), label: economy ? "overall score" : "select economy"} :
      {value: percent(node.weight, root.weight), label: "weight"}
  });

  function changeOptions() {
    wheel.setOptions({depth: Number(get("rings").value), color: colourMode.value});
    get("key").hidden = colourMode.value !== "score";
  }

  function changeData() {
    economy = economies.find(row => row.iso3 === country.value);
    weightMode.options[1].disabled = !economy;
    colourMode.options[1].disabled = !economy;
    if (!economy) {
      weightMode.value = "template";
      colourMode.value = "branch";
    }
    const effective = economy && weightMode.value === "effective";
    const adjusted = effective ? [].concat(economy.adjusted) : [];
    const indices = effective ? [].concat(economy.adjustments) : [];
    const changes = new Map(indices.map((index, i) => [index, adjusted[i]]));
    const leaves = components.map((row, i) => ({
      path: paths[i],
      weight: changes.get(i) ?? row.nominal,
      score: economy?.score[i] ?? null
    }));
    changeOptions();
    wheel.setData(leaves, "All topics");
  }

  for (const economy of economies) country.add(new Option(economy.economy, economy.iso3));
  country.addEventListener("change", changeData);
  weightMode.addEventListener("change", changeData);
  colourMode.addEventListener("change", changeOptions);
  get("rings").addEventListener("change", changeOptions);
  get("up").addEventListener("click", () => wheel.focus(selected.parent));
  get("reset").addEventListener("click", () => wheel.focus(wheel.root));
  changeData();
})();
