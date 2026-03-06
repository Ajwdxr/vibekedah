import fs from 'fs';
const svgText = fs.readFileSync('c:/xampp/htdocs/VibeKedah/public/kedah-map.svg', 'utf8');

// match paths
const pathRegex = /<path[\s\S]*?\/>/g;
let match;
const ids = [];
const details = [];

while ((match = pathRegex.exec(svgText)) !== null) {
  const pathStr = match[0];
  if (pathStr.includes('fill:') && pathStr.includes('stroke:#00000')) {
      const idMatch = pathStr.match(/id="([^"]+)"/);
      if (idMatch) {
          const id = idMatch[1];
          // calculate crude center from "d"
          const dMatch = pathStr.match(/d="([^"]+)"/);
          let cx = 0, cy = 0;
          if (dMatch) {
              const coords = dMatch[1].match(/[0-9.]+/g);
              if (coords && coords.length >= 2) {
                  cx = parseFloat(coords[0]);
                  cy = parseFloat(coords[1]);
              }
          }
          details.push(`${id}: (${cx}, ${cy})`);
      }
  }
}
fs.writeFileSync('c:/xampp/htdocs/VibeKedah/public/path_dump.txt', details.join('\n'));
console.log('done');
