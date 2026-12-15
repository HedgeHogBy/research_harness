// Default estimate formulas: generic serving, ingest and storage arithmetic. `sd init` copies this into a new
// workspace as estimate.formulas.ts; extend it there with domain formulas. Inputs come from calc_input entries in
// intake/assumptions.yaml. Formulas may use earlier formula outputs by name. Missing inputs are reported, not guessed.
// Input names understood:
//   mau, dau_ratio, requests_per_user_day, diurnal_peak_factor, seasonal_peak_factor,
//   daily_updates, ingest_peak_factor, work_amplification,
//   records, bytes_per_record, replica_factor, hot_storage_usd_gb_month,
//   objects, bytes_per_object, object_storage_usd_gb_month,
//   object_views_per_user_day, bytes_per_object_view, cdn_egress_usd_gb
// Self-contained on purpose: a workspace must not import harness internals.
type Formula = { name: string; unit: string; uses: string[]; f: (v: Record<string, number>) => number; why: string };
const GB = 1e9, DAY = 86_400, MONTH = 30;

const formulas: Formula[] = [
  // Traffic
  { name: "dau", unit: "users/day", uses: ["mau", "dau_ratio"], f: (v) => v.mau * v.dau_ratio, why: "MAU × DAU/MAU" },
  { name: "avg_rps", unit: "req/s", uses: ["dau", "requests_per_user_day"], f: (v) => (v.dau * v.requests_per_user_day) / DAY, why: "DAU × requests/user/day / 86400" },
  { name: "peak_rps", unit: "req/s", uses: ["avg_rps", "diurnal_peak_factor", "seasonal_peak_factor"], f: (v) => v.avg_rps * v.diurnal_peak_factor * v.seasonal_peak_factor, why: "avg × diurnal × seasonal" },
  // Ingest
  { name: "ingest_avg_ups", unit: "updates/s", uses: ["daily_updates"], f: (v) => v.daily_updates / DAY, why: "daily_updates / 86400" },
  { name: "ingest_peak_ups", unit: "updates/s", uses: ["ingest_avg_ups", "ingest_peak_factor"], f: (v) => v.ingest_avg_ups * v.ingest_peak_factor, why: "avg × peak factor" },
  { name: "ingest_peak_work_ops", unit: "ops/s", uses: ["ingest_peak_ups", "work_amplification"], f: (v) => v.ingest_peak_ups * v.work_amplification, why: "peak updates × downstream work per update" },
  // Storage and cost
  { name: "hot_db_gb", unit: "GB", uses: ["records", "bytes_per_record", "replica_factor"], f: (v) => (v.records * v.bytes_per_record * v.replica_factor) / GB, why: "records × bytes × replicas" },
  { name: "hot_db_usd_month", unit: "USD/month", uses: ["hot_db_gb", "hot_storage_usd_gb_month"], f: (v) => v.hot_db_gb * v.hot_storage_usd_gb_month, why: "GB × price" },
  { name: "object_gb", unit: "GB", uses: ["objects", "bytes_per_object"], f: (v) => (v.objects * v.bytes_per_object) / GB, why: "objects × bytes" },
  { name: "object_usd_month", unit: "USD/month", uses: ["object_gb", "object_storage_usd_gb_month"], f: (v) => v.object_gb * v.object_storage_usd_gb_month, why: "GB × object price" },
  { name: "cdn_egress_usd_month", unit: "USD/month", uses: ["dau", "object_views_per_user_day", "bytes_per_object_view", "cdn_egress_usd_gb"], f: (v) => ((v.dau * v.object_views_per_user_day * v.bytes_per_object_view * MONTH) / GB) * v.cdn_egress_usd_gb, why: "DAU × views × bytes × 30 / GB × price" },
];

export default formulas;
