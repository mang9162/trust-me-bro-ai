import { Pool } from 'pg'

const pool = new Pool({ connectionString: process.env.DATABASE_URL })

export const db = {
  async query<T = unknown>(sql: string, params: unknown[] = []): Promise<T | undefined> {
    const { rows } = await pool.query(sql, params)
    return rows[0] as T | undefined
  },
}
