import { Router } from 'express'
import { auth } from '../auth'
import { db } from '../db'
import { charge } from '../payment/paymentService'
import type { Order } from '../orders/order'

export const payRouter = Router()

payRouter.post('/orders/:orderId/pay', auth, async (req, res) => {
  const order = await db.query<Order>('SELECT * FROM orders WHERE id = $1', [req.params.orderId])
  const result = await charge(order.total, req.body.cardToken, { timeoutMs: 3000 })
  await db.query('UPDATE orders SET status = $1 WHERE id = $2', ['PAID', order.id])
  res.json({ status: 'PAID', chargeId: result.id })
})
