import http from 'node:http';
import handler from './api/index.js';
http.createServer((req, res) => handler(req, res)).listen(3000, () => console.log('listening'));
