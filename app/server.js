/*
 * Who Throws a Pick This Weekend? - server
 * Final Project, Cloud Application and Multi-Cloud Terraform
 * Author: Lauren Cornia (University of Arkansas)
 *
 * A dependency-free Node.js web server (only built-in modules), so the same
 * zip deploys unchanged to Azure App Service, AWS Elastic Beanstalk and
 * Google App Engine. Each platform tells the app which port to use through
 * the PORT environment variable.
 *
 * Routes
 *   GET /               the ranking page (public/index.html)
 *   GET /model.js       data + interception model used by the page and the API
 *   GET /api/picks      JSON ranking, e.g. /api/picks?defenseWeight=0.5&priorAttempts=150
 *   GET /api/info       environment + cloud name, shown in the page footer
 *   GET /health         health check used by the cloud load balancers
 */
const http = require('http');
const fs = require('fs');
const path = require('path');
const { rank, AS_OF, LEAGUE_RATE } = require('./public/model.js');

const PORT = process.env.PORT || 8080;
// ENVIRONMENT (dev/prod) and CLOUD_PROVIDER are set as app settings by Terraform.
const ENVIRONMENT = process.env.ENVIRONMENT || 'local';
const CLOUD = process.env.CLOUD_PROVIDER || 'local';
const PUBLIC_DIR = path.join(__dirname, 'public');

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.svg': 'image/svg+xml',
};

function sendJson(res, status, body) {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
  res.end(JSON.stringify(body, null, 2));
}

function serveStatic(res, urlPath) {
  const file = urlPath === '/' ? '/index.html' : urlPath;
  // Resolve inside public/ only, so "/../server.js" style paths cannot escape.
  const full = path.normalize(path.join(PUBLIC_DIR, file));
  if (!full.startsWith(PUBLIC_DIR)) return sendJson(res, 403, { error: 'forbidden' });
  fs.readFile(full, (err, data) => {
    if (err) return sendJson(res, 404, { error: 'not found' });
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(full)] || 'application/octet-stream' });
    res.end(data);
  });
}

const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');

  if (url.pathname === '/health') {
    return sendJson(res, 200, { status: 'ok' });
  }

  if (url.pathname === '/api/info') {
    return sendJson(res, 200, { environment: ENVIRONMENT, cloud: CLOUD, node: process.version });
  }

  if (url.pathname === '/api/picks') {
    const opts = {
      defenseWeight: url.searchParams.get('defenseWeight') ?? 0.5,
      priorAttempts: url.searchParams.get('priorAttempts') ?? 150,
    };
    return sendJson(res, 200, { asOf: AS_OF, leagueRate: LEAGUE_RATE, options: opts, results: rank(opts) });
  }

  if (req.method !== 'GET') return sendJson(res, 405, { error: 'method not allowed' });
  return serveStatic(res, url.pathname);
});

server.listen(PORT, () => {
  console.log(`QB interception app listening on port ${PORT} (env=${ENVIRONMENT}, cloud=${CLOUD})`);
});
