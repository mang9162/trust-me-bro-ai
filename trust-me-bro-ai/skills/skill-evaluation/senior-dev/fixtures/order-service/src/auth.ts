import type { Request, Response, NextFunction } from 'express'

export async function auth(req: Request, res: Response, next: NextFunction) {
  const token = req.header('authorization')
  if (!token) return res.status(401).end()
  const verify = await fetch(`${process.env.AUTH_URL}/sessions/verify`, {
    headers: { authorization: token },
  })
  if (!verify.ok) return res.status(401).end()
  res.locals.customer = (await verify.json()) as { id: string }
  next()
}
