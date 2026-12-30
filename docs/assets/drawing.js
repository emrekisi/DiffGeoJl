/* Orthographic projection. Only the drawing is calculated here.
   All reported geometric quantities come from the saved Julia samples. */
function drawPlate(name, parameter, azimuth, elevation, graph, caption) {
  const {sin, cos, PI, hypot} = Math;
  const blue = '#204ec5', ink = '#364866', orange = '#e65420';
  const cx = 320, cy = 248, radius = 188;
  const sa = sin(azimuth), ca = cos(azimuth), se = sin(elevation), ce = cos(elevation);
  function project([x, y, z]) {
    const d = -sa*x + ca*y;
    return [cx + ca*x + sa*y, cy + se*d - ce*z, ce*d + se*z];
  }
  const point = p => p.slice(0, 2).map(x => x.toFixed(2)).join(' ');
  const path = (d, color, width = 1, opacity = 1, dash = '') =>
    `<path d="${d}" stroke="${color}" stroke-width="${width}" opacity="${opacity}"${dash ? ' stroke-dasharray="' + dash + '"' : ''}/>`;
  const segment = (p, q, ...style) => path('M' + point(p) + 'L' + point(q), ...style);
  const circle = ([x, y], r, fill, stroke, width) =>
    `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" stroke="${stroke}" stroke-width="${width}"/>`;
  const text = ([x, y], label, color = ink, size = 21) =>
    `<text x="${x}" y="${y}" fill="${color}" font-size="${size}" font-family="Georgia,serif" font-style="italic" stroke="white" stroke-width="3.5" paint-order="stroke" text-anchor="middle">${label}</text>`;
  const sample = (fn, start = 0, end = 2*PI, n = 120) =>
    Array.from({length:n+1}, (_, i) => project(fn(start + (end-start)*i/n)));
  const line = (points, ...style) => path('M' + points.map(point).join('L'), ...style);
  // Split projected arcs by depth so hidden meridians can be drawn lightly.
  function separate(points) {
    let front = '', back = '';
    for (let i=1; i<points.length; i++) {
      const a = points[i-1], b = points[i];
      const visible = a[2] + b[2] >= 0;
      const start = i === 1 || (points[i-2][2] + a[2] >= 0) !== visible;
      const d = (start ? 'M' + point(a) : '') + 'L' + point(b);
      if (visible) front += d;
      else back += d;
    }
    return [front, back];
  }

  const origin = project([0,0,0]);
  let axes = '', labels = '', figure = '', highlight = '';
  function axis(direction, label, size) {
    const [px,py] = project(direction);
    const dxUnit = px - cx, dyUnit = py - cy;
    if (hypot(dxUnit,dyUnit) < .11) return;
    // Keep arrows outside the sphere and within the export margins after a rotation.
    if (name === 'sphere') size = 228/hypot(dxUnit,dyUnit);
    size = Math.min(size, 283/Math.abs(dxUnit), 214/Math.abs(dyUnit));
    const at = k => project(direction.map(v => v*k*size));
    const tip = at(1), dx = tip[0]-cx, dy = tip[1]-cy, length = hypot(dx,dy);
    if (length < 48) return;
    const along = (a, b) => [tip[0]+(a*dx-b*dy)/length,tip[1]+(a*dy+b*dx)/length];
    axes += segment(at(-.97), origin, ink, 1.15, .66, '5 5') + segment(origin, tip, ink, 1.25, .85);
    axes += line([along(-9,4),tip,along(-9,-4)],ink,1.45);
    labels += text(along(8, Math.abs(dx)<28 ? 18 : -14),label);
  }
  function dot(p, label = 'P') {
    const side = p[0] > cx+22 ? 1 : -1;
    return circle(p, 13, '#fc7b3630', 'none', 0) +
      circle(p, 7.3, orange, '#fff', 2.6) +
      text([p[0]+side*21,p[1]-12],label,'#ab3c11',23);
  }
  const lattice = (s, span, step) => {
    let grid = '';
    for (let v=-span; v<=span; v+=step) {
      grid += segment(project([v,-s,0]),project([v,s,0]),blue,1,.15);
      grid += segment(project([-s,v,0]),project([s,v,0]),blue,1,.15);
    }
    return grid;
  };

  if (name === 'sphere') {
    axis([1,0,0],'x',280);
    axis([0,1,0],'y',280);
    axis([0,0,1],'z',245);
    const sphere = (u,v,r=radius) => [r*sin(u)*cos(v),r*sin(u)*sin(v),r*cos(u)];
    const latitude = u => sample(v => sphere(u,v));
    const meridian = v => sample(u => sphere(u,v),0,PI,70);
    let front = '', back = '';
    function mesh(points, major) {
      const [f,b] = separate(points);
      front += path(f,blue,major ? 1.6 : 1.04, major ? .94 : .78);
      back += path(b,blue,.85,.18);
    }
    for (let j=1; j<20; j++) mesh(latitude(PI*j/20),j===10);
    for (let j=0; j<36; j++) mesh(meridian(PI*j/18),j%9===0);
    figure = circle(origin,radius,'url(#wash)',blue,1.7) + back + front;
    const P = project(sphere(parameter,PI));
    if (!graph) {
      const [near,far] = separate(latitude(parameter));
      const z = project([0,0,radius*cos(parameter)]);
      highlight += path(far,orange,2.35,.84,'5 5') + path(near,orange,3.6);
      highlight += segment(z,P,orange,1.8,.95,'4 4') + segment(origin,P,ink,1.65,.85);
      if (parameter>.25 && parameter<PI-.22) {
        highlight += line(sample(u=>sphere(u,PI,50),0,parameter,32),ink,1.7);
        highlight += text(project(sphere(parameter/2,PI,76)),'u',ink,20);
      }
    } else {
      // A small Cartesian grid on the hemisphere around the selected pole.
      const zSign = cos(parameter)>0 ? 1 : -1;
      for (let a=-60; a<=60; a+=12) {
        const z = b => zSign*Math.sqrt(radius**2-a*a-b*b);
        for (const curve of [b=>[a,b,z(b)],b=>[b,a,z(b)]])
          highlight += line(sample(curve,-60,60,26),orange,1.65);
      }
    }
    highlight += circle(origin,3.1,ink,'white',1) + dot(P);
  } else if (name === 'helix') {
    const unit = 29, r = 2*unit, h = 2*PI*unit;
    axis([1,0,0],'x',210);
    axis([0,1,0],'y',210);
    axis([0,0,1],'z',241);
    const helix = t => [r*cos(t),r*sin(t),unit*t];
    const coil = t => project(helix(t));
    for (let k=0; k<24; k++) {
      const v = k*PI/12;
      figure += segment(project([r*cos(v),r*sin(v),-h]),project([r*cos(v),r*sin(v),h]),blue,.9,.24);
    }
    for (let k=-4; k<=4; k++)
      figure += line(sample(v=>[r*cos(v),r*sin(v),k*h/4]),blue,1.1,.35);
    const P = coil(parameter);
    figure += line(sample(helix,-2*PI,2*PI,320),blue,4.2);
    highlight = segment(project([0,0,unit*parameter]),P,orange,1.9,1,'4 4') + dot(P);
  } else if (name === 'circle') {
    axis([1,0,0],'x',243);
    axis([0,1,0],'y',243);
    axis([0,0,1],'z',232);
    const at = t => [radius*cos(t),radius*sin(t),0];
    const curve = u => project(at(u + u**3));
    figure += lattice(155,144,36) + line(sample(at),blue,3.4);
    for (let i=-12; i<=12; i++) figure += circle(curve(i/10),3.5,blue,'white',1);
    const P = curve(parameter);
    highlight = segment(origin,P,orange,2,1,'5 5') + dot(P);
  } else {
    axis([1,0,0],'x',251);
    axis([0,1,0],'y',245);
    axis([0,0,1],'z',218);
    const at = t => project([180*t,180,0]);
    figure += lattice(188,180,30);
    for (const sign of [-1,1]) {
      figure += segment(at(sign),at(0),blue,3.8) + circle(at(sign),5,'white',blue,2.2);
    }
    highlight = circle(at(0),8,'white',orange,3);
    if (parameter !== 0) highlight += dot(at(parameter));
    else highlight += text([at(0)[0]+10,at(0)[1]-21],'t = 0','#ab3c11',19);
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 640 500" width="1280" height="1000" role="img" aria-label="${caption}">
    <title>${caption}</title>
    <defs><radialGradient id="wash" cx="30%" cy="20%" r="86%">
      <stop stop-color="#f3f8ff" stop-opacity=".6"/><stop offset=".47" stop-color="#a2c5ff" stop-opacity=".32"/>
      <stop offset=".85" stop-color="#537dee" stop-opacity=".38"/><stop offset="1" stop-color="#204cd5" stop-opacity=".52"/>
    </radialGradient></defs>
    <g fill="none" stroke-linejoin="round" stroke-linecap="round">${axes}${figure}${labels}${highlight}</g>
  </svg>`;
}
