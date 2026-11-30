import http from 'k6/http';
import { check, sleep } from 'k6';

// BASE_URL is injected by k6-svc (https://test.<domain>).
const base = (__ENV.BASE_URL || 'http://127.0.0.1:8080').replace(/\/$/, '');

export const options = {
  vus: Number(__ENV.VUS || 1),
  duration: __ENV.DURATION || '30s',
};

export default function () {
  const res = http.get(`${base}/health`);
  check(res, {
    'status is 200': (r) => r.status === 200,
  });
  sleep(1);
}
