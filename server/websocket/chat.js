import { WebSocketServer } from 'ws'
import jwt from 'jsonwebtoken'
import Room from '../models/room.js'
import Message from '../models/message.js'
import User from '../models/user.js'

const connectedUsers = new Map()

export default function initializeChat(server) {

    const wss = new WebSocketServer({ server })

    wss.on('connection', async (ws, req) => {

        try {
            const params = new URLSearchParams(req.url.split('?')[1])
            const token = params.get('token')

            if (!token) {
                ws.close(1008, 'Authentication required')
                return
            }

            const decoded = jwt.verify(token, process.env.JWT_SECRET)
            ws.userId = decoded.id

            connectedUsers.set(decoded.id, ws)
            console.log(`User ${decoded.id} connected`)

            await User.findByIdAndUpdate(decoded.id, { isOnline: true })

            ws.send(JSON.stringify({
                type: 'connected',
                userId: decoded.id
            }))

            await broadcastUserStatus(decoded.id, true)
            await new Promise(resolve => setTimeout(resolve, 500))

            await sendOnlineRoster(decoded.id, ws)

            ws.on('message', async (data) => {
                try {
                    const parsed = JSON.parse(data)

                    if (parsed.type === 'send_message') {
                        await handleSendMessage(ws, parsed)
                    } else if (parsed.type === 'send_file') {
                        await handleSendFile(ws, parsed)
                    } else if (parsed.type === 'typing') {
                        await handleTyping(ws, parsed, true)
                    } else if (parsed.type === 'stop_typing') {
                        await handleTyping(ws, parsed, false)
                    } else if (parsed.type === 'delete_message_everyone') {
                        await handleDeleteMessageEveryone(ws, parsed)
                    } else if (parsed.type === 'edit_message') {
                        await handleEditMessage(ws, parsed)
                    }

                } catch (error) {
                    console.error(error)
                    ws.send(JSON.stringify({
                        type: 'error',
                        message: 'Invalid message format'
                    }))
                }
            })

            ws.on('close', async () => {
                connectedUsers.delete(decoded.id)
                console.log(`User ${decoded.id} disconnected`)

                const now = new Date()
                await User.findByIdAndUpdate(decoded.id, {
                    isOnline: false,
                    lastSeen: now
                })

                await broadcastUserStatus(decoded.id, false, now)
            })

        } catch (error) {
            console.error(error)
            ws.close(1008, 'Invalid token')
        }
    })

    return wss
}

async function broadcastUserStatus(userId, isOnline, lastSeen = null) {
    // find all rooms this user is a member of
    const rooms = await Room.find({ members: userId })

    const notifiedUsers = new Set() // avoid notifying same user twice

    const payload = JSON.stringify({
        type: isOnline ? 'user_online' : 'user_offline',
        userId,
        lastSeen: lastSeen ? lastSeen.toISOString() : null
    })

    rooms.forEach(room => {
        room.members.forEach(memberId => {
            const memberIdStr = memberId.toString()

            if (memberIdStr === userId) return // skip self
            if (notifiedUsers.has(memberIdStr)) return // skip duplicates

            notifiedUsers.add(memberIdStr)

            const memberWs = connectedUsers.get(memberIdStr)
            if (memberWs && memberWs.readyState === memberWs.OPEN) {
                memberWs.send(payload)
            }
        })
    })
}

async function handleSendMessage(ws, parsed) {
    const { roomId, content, replyToId } = parsed

    if (!roomId || !content?.trim()) {
        ws.send(JSON.stringify({
            type: 'error',
            message: 'roomId and content are required'
        }))
        return
    }

    const room = await Room.findById(roomId)
    if (!room) {
        ws.send(JSON.stringify({ type: 'error', message: 'Room not found' }))
        return
    }

    const isMember = room.members.some(
        member => member.toString() === ws.userId
    )
    if (!isMember) {
        ws.send(JSON.stringify({ type: 'error', message: 'You are not a member of this room' }))
        return
    }

    const message = await Message.create({
        sender: ws.userId,
        room: roomId,
        content: content.trim(),
        messageType: 'text',
        replyTo: replyToId || null,
    })

    await message.populate('sender', 'username')


    if (message.replyTo) {
        await message.populate({
            path: 'replyTo',
            populate: { path: 'sender', select: 'username' }
        })
    }

    room.lastActivity = new Date()
    await room.save()

    const payload = JSON.stringify({ type: 'new_message', message })

    room.members.forEach(memberId => {
        const memberWs = connectedUsers.get(memberId.toString())
        if (memberWs && memberWs.readyState === memberWs.OPEN) {
            memberWs.send(payload)
        }
    })
}

async function handleSendFile(ws, parsed) {
    const { roomId, fileUrl, fileName, fileSize, messageType, replyToId } = parsed

    if (!roomId || !fileUrl) {
        ws.send(JSON.stringify({
            type: 'error',
            message: 'roomId and fileUrl are required'
        }))
        return
    }

    const room = await Room.findById(roomId)
    if (!room) {
        ws.send(JSON.stringify({ type: 'error', message: 'Room not found' }))
        return
    }

    const isMember = room.members.some(
        member => member.toString() === ws.userId
    )
    if (!isMember) {
        ws.send(JSON.stringify({ type: 'error', message: 'You are not a member of this room' }))
        return
    }

    const message = await Message.create({
        sender: ws.userId,
        room: roomId,
        content: '',
        messageType: messageType || 'file',
        fileUrl,
        fileName,
        fileSize,
        replyTo: replyToId || null,
    })

    await message.populate('sender', 'username')

    if (message.replyTo) {
        await message.populate({
            path: 'replyTo',
            populate: { path: 'sender', select: 'username' }
        })
    }

    room.lastActivity = new Date()
    await room.save()

    const payload = JSON.stringify({ type: 'new_message', message })

    room.members.forEach(memberId => {
        const memberWs = connectedUsers.get(memberId.toString())
        if (memberWs && memberWs.readyState === memberWs.OPEN) {
            memberWs.send(payload)
        }
    })
}
async function sendOnlineRoster(userId, ws) {
    // find all rooms this user is in
    const rooms = await Room.find({ members: userId })

    const onlineUserIds = new Set()

    rooms.forEach(room => {
        room.members.forEach(memberId => {
            const memberIdStr = memberId.toString()
            if (memberIdStr === userId) return // skip self

            // check if this member has an active WebSocket connection
            if (connectedUsers.has(memberIdStr)) {
                onlineUserIds.add(memberIdStr)
            }
        })
    })

    if (onlineUserIds.size === 0) return

    ws.send(JSON.stringify({
        type: 'online_roster',
        userIds: Array.from(onlineUserIds)
    }))
}

async function handleTyping(ws, parsed, isTyping) {
    const { roomId } = parsed

    if (!roomId) return

    const room = await Room.findById(roomId)
    if (!room) return

    const isMember = room.members.some(
        member => member.toString() === ws.userId
    )
    if (!isMember) return

    const payload = JSON.stringify({
        type: isTyping ? 'user_typing' : 'user_stop_typing',
        roomId,
        userId: ws.userId,
    })

    room.members.forEach(memberId => {
        if (memberId.toString() === ws.userId) return

        const memberWs = connectedUsers.get(memberId.toString())
        if (memberWs && memberWs.readyState === memberWs.OPEN) {
            memberWs.send(payload)
        }
    })
}
async function handleDeleteMessageEveryone(ws, parsed) {
    const { messageId, roomId } = parsed

    const message = await Message.findById(messageId)
    if (!message) return
    if (message.sender.toString() !== ws.userId) return

    const room = await Room.findById(roomId)
    if (!room) return

    const payload = JSON.stringify({
        type: 'message_deleted',
        messageId,
        roomId
    })

    room.members.forEach(memberId => {
        const memberWs = connectedUsers.get(memberId.toString())
        if (memberWs && memberWs.readyState === memberWs.OPEN) {
            memberWs.send(payload)
        }
    })
}

async function handleEditMessage(ws, parsed) {
    const { messageId, roomId, content } = parsed

    if (!content?.trim()) return

    const message = await Message.findById(messageId)
    if (!message) return
    if (message.sender.toString() !== ws.userId) return

    const room = await Room.findById(roomId)
    if (!room) return

    const payload = JSON.stringify({
        type: 'message_edited',
        messageId,
        roomId,
        content: content.trim()
    })

    room.members.forEach(memberId => {
        const memberWs = connectedUsers.get(memberId.toString())
        if (memberWs && memberWs.readyState === memberWs.OPEN) {
            memberWs.send(payload)
        }
    })
}