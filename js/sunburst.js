// Draw a drillable sunburst from weighted leaf paths. No browser libraries.
window.createSunburst = function ({canvas, onFocus, onHover, centerLabel}) {
  const context = canvas.getContext("2d");
  const circle = 2 * Math.PI;
  const start = -Math.PI / 2;
  const palette = [174, 213, 261, 307, 14, 40, 72, 134, 193, 331];
  const number = new Intl.NumberFormat("en-GB", {maximumFractionDigits: 2});
  let root, current, nodes, rings = [], hover = null;
  let size = 0, inner = 0, ringWidth = 0, depthLimit = 6, colorBy = "branch";

  function makeNode(id, label, parent, shortLabel = label) {
    return {id, label, shortLabel, parent, children: [], weight: 0,
      scoreTotal: 0, scoredWeight: 0, score: null};
  }

  function setData(leaves, rootLabel = "All weights") {
    const previous = current?.id;
    root = makeNode("[]", rootLabel, null);
    nodes = new Map([[root.id, root]]);
    const assigned = new Set();
    for (const {path, weight, score = null} of leaves) {
      if (!Array.isArray(path) || !path.length || !Number.isFinite(weight) ||
          weight < 0 || (score !== null && (!Number.isFinite(score) || score < 0 || score > 100))) {
        throw new Error("Each row needs a path, a non-negative weight and an optional score in [0,100].");
      }
      let parent = root;
      const ids = [];
      for (const part of path) {
        if (typeof part.id !== "string" || !part.id ||
            typeof part.label !== "string" || !part.label) {
          throw new Error("Each path entry needs a string ID and label.");
        }
        ids.push(part.id);
        const id = JSON.stringify(ids);
        if (!nodes.has(id)) {
          const node = makeNode(id, part.label, parent, part.shortLabel);
          nodes.set(id, node);
          parent.children.push(node);
        }
        const node = nodes.get(id);
        if (assigned.has(id) || node.label !== part.label) {
          throw new Error("Paths must identify leaf nodes and use consistent labels.");
        }
        parent = node;
      }
      if (parent.children.length) throw new Error("Only leaf nodes can carry input weights.");
      assigned.add(parent.id);
      for (let node = parent; node; node = node.parent) {
        node.weight += weight;
        if (score !== null) {
          node.scoreTotal += weight * score;
          node.scoredWeight += weight;
        }
      }
    }
    for (const node of nodes.values()) {
      if (node.scoredWeight > 0) node.score = node.scoreTotal / node.scoredWeight;
    }
    focus(nodes.get(previous) ?? root);
  }

  function focus(node) {
    current = node;
    hover = null;
    draw();
    onHover?.(null);
    onFocus?.(node, root);
  }

  function color(node, hue, depth, alternate) {
    if (colorBy === "score") {
      if (node.score === null) return "#d8dedb";
      const p = node.score / 100;
      const h = p < .5 ? 29 + p * 92 : 75 + (p - .5) * 196;
      return `hsl(${h} 49% ${83 - 46 * p}%)`;
    }
    return `hsl(${hue} ${54 - depth * 3}% ${37 + depth * 6 + alternate * 5}%)`;
  }

  function layout(node, left, span, depth, hue) {
    if (!node.weight || depth >= rings.length) return;
    let cursor = left;
    node.children.forEach((child, i) => {
      if (!child.weight) return;
      const width = span * child.weight / node.weight;
      const branchHue = node === current ? palette[i % palette.length] : hue;
      rings[depth].push({node: child, from: cursor, to: cursor + width,
        fill: color(child, branchHue, depth, i % 2)});
      layout(child, cursor, width, depth + 1, branchHue);
      cursor += width;
    });
  }

  function visibleDepth(node) {
    let row = [node];
    let depth = 0;
    while (depth < depthLimit && row.length) {
      row = row.flatMap(parent => parent.children.filter(child => child.weight > 0));
      if (row.length) depth++;
    }
    return Math.max(depth, 1);
  }

  function draw() {
    if (!current) return;
    size = canvas.clientWidth;
    if (!size) return;
    const dpr = window.devicePixelRatio || 1;
    canvas.width = Math.round(size * dpr);
    canvas.height = canvas.width;
    const radius = size * .487;
    inner = radius * .275;
    rings = Array.from({length: visibleDepth(current)}, () => []);
    ringWidth = (radius - inner) / rings.length;
    layout(current, start, circle, 0, 0);

    context.setTransform(dpr, 0, 0, dpr, size * dpr / 2, size * dpr / 2);
    for (const [depth, ring] of rings.entries()) {
      const r = outerRadius(depth);
      const lower = r - ringWidth + .7;
      for (const segment of ring) {
        const width = segment.to - segment.from;
        const gap = Math.min(width * .18, .8 / r);
        const a = segment.from + gap / 2;
        const b = segment.to - gap / 2;
        context.beginPath();
        context.arc(0, 0, r, a, b);
        context.arc(0, 0, lower, b, a, true);
        context.closePath();
        context.fillStyle = segment.fill;
        context.fill();
        if (segment.node === hover) {
          context.lineWidth = 1.5;
          context.strokeStyle = "#183b39";
          context.stroke();
        }
        const label = segment.node.shortLabel;
        const mid = (a + b) / 2;
        const maxWidth = (b - a) * (lower + r) / 2 - 9;
        context.font = `600 ${size < 400 ? 10 : 11}px system-ui`;
        if (depth > 1 || width >= circle - .01 || context.measureText(label).width > maxWidth) continue;
        context.save();
        const center = (lower + r) / 2;
        context.translate(center * Math.cos(mid), center * Math.sin(mid));
        let rotation = mid + Math.PI / 2;
        if (Math.cos(rotation) < 0) rotation += Math.PI;
        context.rotate(rotation);
        context.fillStyle = "#142725";
        if (colorBy === "branch" && depth === 0) context.fillStyle = "#fff";
        if (colorBy === "score" && segment.node.score > 74) context.fillStyle = "#fff";
        context.textAlign = "center";
        context.textBaseline = "middle";
        context.fillText(label, 0, 0);
        context.restore();
      }
    }
    context.textBaseline = "middle";
    context.textAlign = "center";
    context.fillStyle = "#133c38";
    context.font = `650 ${Math.min(size * .048, 31)}px system-ui`;
    const defaultValue = root.weight > 0 ?
      number.format(100 * current.weight / root.weight) + "%" : "—";
    const {value, label} = centerLabel?.(current, root) ??
      {value: defaultValue, label: "weight"};
    context.fillText(value, 0, -6);
    context.font = `${size < 400 ? 10 : 12}px system-ui`;
    context.fillStyle = "#4e6662";
    context.fillText(label, 0, 16);
  }

  function outerRadius(depth) {
    return inner + ringWidth * (depth + 1) - .7;
  }

  function locate(event) {
    const rect = canvas.getBoundingClientRect();
    const x = event.clientX - rect.left - size / 2;
    const y = event.clientY - rect.top - size / 2;
    const r = Math.hypot(x, y);
    if (r < inner) return current.parent;
    const depth = Math.floor((r - inner) / ringWidth);
    if (depth >= rings.length) return null;
    const theta = (Math.atan2(y, x) - start + circle) % circle + start;
    return rings[depth].find(s => theta >= s.from && theta < s.to)?.node ?? null;
  }

  canvas.addEventListener("pointermove", event => {
    if (!current) return;
    const node = locate(event);
    canvas.style.cursor = node ? "pointer" : "default";
    if (node !== hover) {
      hover = node;
      draw();
    }
    onHover?.(node, event);
  });
  canvas.addEventListener("pointerleave", () => {
    hover = null;
    draw();
    onHover?.(null);
  });
  canvas.addEventListener("click", event => {
    const node = current && locate(event);
    if (node) focus(node);
  });
  new ResizeObserver(draw).observe(canvas);
  return {
    setData, focus, get root() { return root; },
    setOptions({depth = depthLimit, color = colorBy}) {
      depthLimit = depth;
      colorBy = color;
      draw();
    }
  };
};
