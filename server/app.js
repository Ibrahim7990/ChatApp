import roomRouter from './routes/room.js'
import express from 'express'
import mongoose from 'mongoose'
import cors from 'cors'
import dotenv from 'dotenv'
import { createServer } from 'http'
import initializeChat from './websocket/chat.js'
import connectDb from './db/connectDb.js'
import authRouter from './routes/auth.js'
import uploadRouter from './routes/upload.js'
import messageRouter from './routes/message.js'
dotenv.config()

const app = express()

app.use(cors())
app.use(express.json())
app.use('/api/rooms', roomRouter)
app.use('/api/auth', authRouter)
app.use('/api/upload', uploadRouter) 
app.use('/api/messages', messageRouter)

const server = createServer(app)
initializeChat(server)

const PORT = process.env.PORT || 5000

connectDb()
  .then(() => {
    console.log('Connected to MongoDB')
    server.listen(PORT, () => {
      console.log(`Server running on port ${PORT}`)
    })
  })
  .catch((error) => {
    console.error('MongoDB connection error:', error)
  })