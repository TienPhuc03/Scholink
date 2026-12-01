import { useEffect, useState } from 'react';
import QRCode from 'qrcode';
import {
  Wallet, QrCode, RefreshCw, ExternalLink, ShieldCheck, Sparkles, CheckCircle2, Clock, FlaskConical,
} from 'lucide-react';
import { get, post, uid } from '../api.js';
import {
  CopyBox, Kpi, Loader, Modal, Pill, fmtDateTime, fmtNum, fmtVnd, useAsync, useToast,
} from '../ui.jsx';

const SKUS = [
  {
    skuCode: 'OPPORTUNITY_BOOST',
    name: 'Ghim Nổi Bật Cơ Hội (7 Ngày)',
    badge: 'Organizer',
    desc: 'Đẩy bài đăng học bổng/cuộc thi lên top danh sách khám phá.',
  },
  {
    skuCode: 'VERIFICATION_BADGE',
    name: 'Huy Hiệu Xác Minh (Tích Xanh)',
    badge: 'Tích xanh',
    desc: 'Hiển thị huy hiệu xác thực hồ sơ và tăng độ tin cậy.',
  },
  {
    skuCode: 'PLUS_1_MONTH',
    name: 'Scholink Plus (1 Tháng)',
    badge: 'Phổ biến',
    desc: 'Mở khóa toàn bộ tính năng nâng cao trong 30 ngày.',
  },
  {
    skuCode: 'PLUS_1_YEAR',
    name: 'Scholink Plus VIP (1 Năm)',
    badge: 'Tiết kiệm',
    desc: 'Gói đặc quyền toàn năm kèm ưu tiên nhắc hạn và hỗ trợ.',
  },
];

const PRESETS = [50000, 100000, 200000, 500000];

export default function WalletPayOS() {
  const toast = useToast();
  const state = useAsync(async () => {
    const [wallet, ent, capabilities] = await Promise.all([
      get('/api/v1/wallet'),
      get('/api/v1/wallet/entitlements'),
      get('/api/v1/wallet/capabilities'),
    ]);
    return { wallet, ent, capabilities };
  });

  const [amount, setAmount] = useState(100000);
  const [provider, setProvider] = useState('PAYOS');
  const [creating, setCreating] = useState(false);
  const [buyingSku, setBuyingSku] = useState(null);
  const [activeOrder, setActiveOrder] = useState(null);

  const createTopup = async (selectedProvider) => {
    const val = Number(amount);
    if (!Number.isInteger(val) || val < 10000 || val > 5000000) {
      toast('Số tiền nạp phải là số nguyên từ 10.000 ₫ đến 5.000.000 ₫', 'error');
      return;
    }
    setCreating(true);
    try {
      const order = await post(
        '/api/v1/payments/topups',
        { amountVnd: val, provider: selectedProvider },
        { 'Idempotency-Key': uid('portal_topup') },
      );
      setActiveOrder(order);
    } catch (e) {
      toast(e.message, 'error');
    } finally {
      setCreating(false);
    }
  };

  const buySku = async (sku) => {
    setBuyingSku(sku.skuCode);
    try {
      await post(
        '/api/v1/wallet/purchases',
        { skuCode: sku.skuCode },
        { 'Idempotency-Key': uid('portal_pur') },
      );
      toast(`Đã kích hoạt ${sku.name}`);
      state.reload();
    } catch (e) {
      toast(e.message, 'error');
    } finally {
      setBuyingSku(null);
    }
  };

  return (
    <>
      <div className="page-head">
        <div>
          <h1 className="page-title">Ví VND &amp; Thanh toán PayOS</h1>
          <p className="page-sub">Nạp tiền VietQR qua PayOS, đối soát đơn treo và quản lý gói dịch vụ SKU.</p>
        </div>
        <button className="btn btn-neutral" onClick={state.reload} disabled={state.loading}>
          <RefreshCw size={16} /> Làm mới
        </button>
      </div>

      {state.error && state.data && <div className="error-box" role="alert">{state.error.message}</div>}
      <Loader state={state}>
        {({ wallet, ent, capabilities }) => {
          const activeSkus = ent?.activeSkus || [];
          const purchases = ent?.purchases || [];
          const { topupProviders, skuPrices, payosMode } = capabilities;
          const selectedProvider = topupProviders.includes(provider) ? provider : topupProviders[0];
          return (
            <>
              <div className="grid-kpi">
                <Kpi
                  label="Số dư khả dụng"
                  value={fmtVnd(wallet.availableVnd)}
                  icon={<Wallet size={16} />}
                  tone="success"
                  foot={<span className="muted num">Tổng: {fmtVnd(wallet.balanceVnd)}</span>}
                />
                <Kpi
                  label="Đang tạm giữ"
                  value={fmtVnd(wallet.heldVnd)}
                  icon={<Clock size={16} />}
                  tone="warning"
                />
                <Kpi
                  label="Đặc quyền đang bật"
                  value={fmtNum(activeSkus.length)}
                  icon={<Sparkles size={16} />}
                  foot={(
                    <div className="row wrap">
                      {activeSkus.length
                        ? activeSkus.map((s) => <Pill key={s} tone="info" dot={false}>{s}</Pill>)
                        : <span className="faint">Chưa kích hoạt gói nào</span>}
                    </div>
                  )}
                />
              </div>

              <div className="grid-2">
                <section className="card">
                  <div className="card-head">
                    <div className="card-title">Gói dịch vụ &amp; Nâng cấp (SKU)</div>
                  </div>
                  <div className="card-pad stack" style={{ gap: 12 }}>
                    {SKUS.map((sku) => {
                      const owned = activeSkus.includes(sku.skuCode);
                      return (
                        <div
                          key={sku.skuCode}
                          className="card"
                          style={{ padding: 14, display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 12, flexWrap: 'wrap' }}
                        >
                          <div className="stack" style={{ flex: '1 1 240px', gap: 4 }}>
                            <div className="row wrap">
                              <strong>{sku.name}</strong>
                              <span className="chip">{sku.badge}</span>
                              {owned && <Pill tone="success">Đang hoạt động</Pill>}
                            </div>
                            <span className="muted" style={{ fontSize: 13 }}>{sku.desc}</span>
                          </div>
                          <div className="row">
                            <strong className="num" style={{ color: 'var(--primary)' }}>{fmtVnd(skuPrices[sku.skuCode])}</strong>
                            <button
                              className="btn btn-sm btn-primary"
                              disabled={Boolean(buyingSku) || Boolean(state.error)}
                              onClick={() => buySku(sku)}
                            >
                              {buyingSku === sku.skuCode ? <span className="spinner" /> : 'Mua ngay'}
                            </button>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                </section>

                <section className="card">
                  <div className="card-head">
                    <div className="card-title">Nạp tiền VietQR / PayOS</div>
                  </div>
                  <div className="card-pad stack" style={{ gap: 14 }}>
                    <div className="field">
                      <span className="field-label">Chọn nhanh mệnh giá</span>
                      <div className="segmented" style={{ width: '100%', justifyContent: 'space-between' }}>
                        {PRESETS.map((p) => (
                          <button
                            key={p}
                            type="button"
                            className={Number(amount) === p ? 'active' : ''}
                            style={{ flex: 1 }}
                            onClick={() => setAmount(p)}
                          >
                            {p / 1000}k
                          </button>
                        ))}
                      </div>
                    </div>

                    <label className="field">
                      <span className="field-label">Số tiền (VND, 10.000 – 5.000.000)</span>
                      <input
                        className="input num"
                        type="number"
                        min={10000}
                        max={5000000}
                        step={10000}
                        value={amount}
                        onChange={(e) => setAmount(e.target.value)}
                      />
                    </label>

                    <label className="field">
                      <span className="field-label">Cổng thanh toán</span>
                      <select className="select" value={selectedProvider ?? ''} disabled={!selectedProvider} onChange={(e) => setProvider(e.target.value)}>
                        {!selectedProvider && <option value="">Chưa có cổng thanh toán</option>}
                        {topupProviders.map((code) => (
                          <option key={code} value={code}>
                            {code === 'PAYOS' ? (payosMode === 'MOCK' ? 'PayOS (mô phỏng)' : 'PayOS (VietQR)') : 'Sandbox'}
                          </option>
                        ))}
                      </select>
                    </label>

                    {!selectedProvider && <p className="muted">Nạp tiền đang tạm thời không khả dụng.</p>}
                    <button className="btn btn-primary" disabled={creating || !selectedProvider || Boolean(state.error)} onClick={() => createTopup(selectedProvider)}>
                      {creating ? <span className="spinner" /> : <QrCode size={16} />} Tạo mã VietQR nạp {fmtVnd(Number(amount) || 0)}
                    </button>
                  </div>
                </section>
              </div>

              <section className="card">
                <div className="card-head">
                  <div className="card-title">Lịch sử kích hoạt &amp; mua gói</div>
                </div>
                <div className="table-wrap">
                  <table>
                    <thead>
                      <tr>
                        <th>Gói SKU</th>
                        <th>Mã tham chiếu</th>
                        <th>Số tiền</th>
                        <th>Trạng thái</th>
                        <th>Mua lúc</th>
                        <th>Hết hạn</th>
                      </tr>
                    </thead>
                    <tbody>
                      {purchases.map((p) => (
                        <tr key={p.id}>
                          <td><strong>{p.skuCode}</strong></td>
                          <td><span className="id-pill">{p.refId || p.id}</span></td>
                          <td className="num">{fmtVnd(p.amountVnd)}</td>
                          <td><Pill tone="success">{p.status}</Pill></td>
                          <td className="num muted">{fmtDateTime(p.createdAt)}</td>
                          <td className="num muted">{fmtDateTime(p.expiresAt)}</td>
                        </tr>
                      ))}
                      {!purchases.length && (
                        <tr><td colSpan={6}><div className="empty">Chưa có giao dịch mua gói nào.</div></td></tr>
                      )}
                    </tbody>
                  </table>
                </div>
              </section>
            </>
          );
        }}
      </Loader>

      {activeOrder && (
        <TopupModal
          initialOrder={activeOrder}
          capabilities={state.data.capabilities}
          onClose={() => setActiveOrder(null)}
          onPaid={state.reload}
        />
      )}
    </>
  );
}

function TopupModal({ initialOrder, capabilities, onClose, onPaid }) {
  const toast = useToast();
  const [order, setOrder] = useState(initialOrder);
  const [qrDataUrl, setQrDataUrl] = useState('');
  const [busy, setBusy] = useState(false);

  const isUrl = /^https?:\/\//i.test(order.qrCode || '');
  const isPending = order.status === 'PENDING';
  const canSimulate = capabilities.sandboxEnabled &&
    (order.provider === 'SANDBOX' || capabilities.payosMode === 'MOCK');

  useEffect(() => {
    if (!order.qrCode || isUrl) {
      setQrDataUrl('');
      return;
    }
    let alive = true;
    QRCode.toDataURL(order.qrCode, { width: 240, margin: 1 })
      .then((url) => { if (alive) setQrDataUrl(url); })
      .catch(() => { if (alive) setQrDataUrl(''); });
    return () => { alive = false; };
  }, [order.qrCode, isUrl]);

  useEffect(() => {
    if (!isPending || busy) return undefined;
    let active = true;
    let timer;
    const poll = async () => {
      try {
        const next = await get(`/api/v1/payments/orders/${order.orderId}/status`);
        if (active) setOrder((prev) => ({ ...prev, ...next }));
      } catch {
        // Bỏ qua lỗi mạng tạm thời khi polling
      }
      if (active) timer = setTimeout(poll, 3000);
    };
    timer = setTimeout(poll, 3000);
    return () => { active = false; clearTimeout(timer); };
  }, [order.orderId, isPending, busy]);

  useEffect(() => {
    if (order.status === 'SUCCEEDED') onPaid();
  }, [order.status, onPaid]);

  const reconcile = async () => {
    setBusy(true);
    try {
      const next = await post(`/api/v1/payments/orders/${order.orderId}/reconcile`, {});
      setOrder((prev) => ({ ...prev, ...next }));
      if (next.status === 'SUCCEEDED') {
        toast(`Đối soát thành công: đã cộng ${fmtVnd(order.amountVnd)}!`);
      } else {
        toast(`Trạng thái đơn hiện tại: ${next.status}`);
      }
    } catch (e) {
      toast(e.message, 'error');
    } finally {
      setBusy(false);
    }
  };

  const simulateSuccess = async () => {
    setBusy(true);
    try {
      const res = await post(`/api/v1/payments/orders/${order.orderId}/simulate-success`, {});
      setOrder((prev) => ({ ...prev, status: res.status || 'SUCCEEDED' }));
      toast(`Đã giả lập nạp thành công ${fmtVnd(order.amountVnd)}`);
    } catch (e) {
      toast(e.message, 'error');
    } finally {
      setBusy(false);
    }
  };

  const succeeded = order.status === 'SUCCEEDED';

  return (
    <Modal
      title="Thanh toán VietQR / PayOS"
      icon={<QrCode size={20} color="var(--primary)" />}
      onClose={onClose}
      footer={(
        <>
          {order.checkoutUrl && isPending && (
            <a className="btn btn-neutral" href={order.checkoutUrl} target="_blank" rel="noreferrer">
              <ExternalLink size={15} /> Mở cổng PayOS
            </a>
          )}
          {isPending && (
            <>
              <button className="btn btn-tint" disabled={busy} onClick={reconcile}>
                <RefreshCw size={15} /> Kiểm tra ngay
              </button>
              {canSimulate && (
                <button className="btn btn-neutral" disabled={busy} onClick={simulateSuccess}>
                  <FlaskConical size={15} /> Giả lập (Dev)
                </button>
              )}
            </>
          )}
          <button className="btn btn-primary" onClick={onClose}>
            {succeeded ? 'Hoàn tất' : 'Đóng'}
          </button>
        </>
      )}
    >
      <div className="entity-strip">
        <strong>Đơn #{order.orderCode}</strong>
        <Pill tone={succeeded ? 'success' : order.status === 'PENDING' ? 'warning' : 'error'}>
          {order.status}
        </Pill>
      </div>

      {succeeded ? (
        <div className="stack" style={{ alignItems: 'center', padding: '16px 0', gap: 10 }}>
          <CheckCircle2 size={54} color="var(--success)" />
          <strong style={{ fontSize: 18 }}>Thanh toán thành công!</strong>
          <span className="muted num">Đã cộng {fmtVnd(order.amountVnd)} vào ví của bạn.</span>
        </div>
      ) : isPending ? (
        <>
          <div style={{ display: 'grid', placeItems: 'center', padding: 14, background: 'var(--sidebar)', borderRadius: 12 }}>
            {isUrl ? (
              <img src={order.qrCode} alt="VietQR" style={{ width: 220, height: 220, borderRadius: 8, background: '#fff' }} />
            ) : qrDataUrl ? (
              <img src={qrDataUrl} alt="PayOS QR" style={{ width: 220, height: 220, borderRadius: 8, background: '#fff' }} />
            ) : (
              <span className="muted">Chưa có mã QR cho đơn này.</span>
            )}
            <strong className="num" style={{ fontSize: 20, marginTop: 10, color: 'var(--primary)' }}>
              {fmtVnd(order.amountVnd)}
            </strong>
            <span className="muted" style={{ fontSize: 12, marginTop: 4 }}>
              Tự động kiểm tra trạng thái mỗi 3 giây…
            </span>
          </div>

          <div>
            <div className="overline" style={{ marginBottom: 6 }}>Mã đơn PayOS</div>
            <CopyBox value={String(order.orderCode)} />
          </div>
          {!isUrl && order.qrCode && (
            <div>
              <div className="overline row" style={{ marginBottom: 6 }}>
                <ShieldCheck size={14} color="var(--success)" /> Chuỗi VietQR EMVCo
              </div>
              <CopyBox value={order.qrCode} />
            </div>
          )}
        </>
      ) : (
        <p className="muted">Đơn đã kết thúc. Bạn có thể đóng cửa sổ và tạo đơn mới.</p>
      )}
    </Modal>
  );
}
