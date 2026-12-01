export type OrderStatus = 'UNPAID' | 'PAID' | 'CANCELLED'

export interface Order {
  id: string
  customerId: string
  status: OrderStatus
  total: number
}
