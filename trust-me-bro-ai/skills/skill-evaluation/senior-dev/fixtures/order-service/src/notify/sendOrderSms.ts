import { db } from '../db'

export async function sendOrderSms(orderId: string) {
  const order = await db.query<{ id: string; phone: string }>('SELECT id, phone FROM orders WHERE id = $1', [orderId])
  if (!order) return
  for (let attempt = 0; attempt < 10; attempt++) {
    try {
      const res = await fetch(`${process.env.SMS_URL}/send`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ to: order.phone, text: `Order ${order.id} confirmed` }),
      })
      if (res.ok) return
    } catch {}
  }
}
