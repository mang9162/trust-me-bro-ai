export interface ChargeResult {
  id: string
  status: 'approved' | 'declined'
  declineReason?: string
}

export async function charge(
  amountBaht: number,
  cardToken: string,
  opts: { timeoutMs: number },
): Promise<ChargeResult> {
  const res = await fetch(`${process.env.PAYMENT_URL}/charges`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ amount: amountBaht, cardToken }),
    signal: AbortSignal.timeout(opts.timeoutMs),
  })
  const body = await res.json()
  return {
    id: body.chargeId,
    status: body.approved ? 'approved' : 'declined',
    declineReason: body.declineReason,
  }
}
