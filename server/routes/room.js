import express from 'express'
import auth_middleware from '../middleware/auth.js'
import Room from '../models/room.js'
import Message from '../models/message.js'

const roomRouter = express.Router()

// CREATE A ROOM
roomRouter.post('/', auth_middleware, async (req, res) => {
    try {
        const { name, description, isPrivate } = req.body
        const userId = req.user.id

        if (!name?.trim()) {
            return res.status(400).json({
                message: 'Room name is required.'
            })
        }

        const existingRoom = await Room.findOne({
            name: name.trim()
        })

        if (existingRoom) {
            return res.status(400).json({
                message: 'Room already exists.'
            })
        }

        const room = await Room.create({
            name: name.trim(),
            description,
            isPrivate: isPrivate || false,
            creator: userId,
            members: [userId]
        })

        res.status(201).json(room)

    } catch (error) {
        console.error(error)

        res.status(500).json({
            message: 'Server error.'
        })
    }
});

// GET ALL ROOMS THE USER IS A MEMBER OF
roomRouter.get('/', auth_middleware, async (req, res) => {
    try {
        const userId = req.user.id
        const rooms = await Room.find({ members: userId }).sort({ lastActivity: -1 })
        res.status(200).json(rooms)
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})

roomRouter.get('/discover', auth_middleware, async (req, res) => {
    try {
        const userId = req.user.id;

        console.log('userId:', userId);

        const allPublic = await Room.find({ isPrivate: false });
        console.log('all public rooms:', allPublic.length);
        allPublic.forEach(r => console.log('room:', r.name, 'members:', r.members));

        const rooms = await Room.find({
            isPrivate: false,
            members: { $nin: [userId] }
        }).populate('creator', 'username');

        console.log('discovered rooms:', rooms.length);

        res.status(200).json(rooms);
    } catch (error) {
        res.status(500).json({ message: 'Server error', error: error.message });
    }
});

// JOIN A ROOM
// JOIN A ROOM
roomRouter.post('/:id/join', auth_middleware, async (req, res) => {
    try {
        const roomId = req.params.id
        const userId = req.user.id

        const room = await Room.findById(roomId)

        if (!room) {
            return res.status(404).json({
                message: 'Room not found.'
            })
        }

        const isMember = room.members.some(
            member => member.toString() === userId
        )

        if (isMember) {
            return res.status(400).json({
                message: 'You are already a member of this room.'
            })
        }

        room.members.push(userId)
        room.lastActivity = new Date()

        await room.save()

        res.status(200).json({
            message: 'Joined room successfully.',
            room
        })

    } catch (error) {
        console.error(error)

        res.status(500).json({
            message: 'Server error.'
        })
    }
});

// GET MESSAGE HISTORY FOR A ROOM
roomRouter.get('/:id/messages', auth_middleware, async (req, res) => {
    try {
        const roomId = req.params.id
        const userId = req.user.id

        const room = await Room.findById(roomId)
        if (!room) {
            return res.status(404).json({ message: 'Room not found.' })
        }

        const isMember = room.members.some(
            member => member.toString() === userId
        )

        if (!isMember) {
            return res.status(403).json({ message: 'You are not a member of this room.' })
        }

        const messages = await Message.find({
            room: roomId,
            isDeleted: false,
            deletedFor: { $nin: [userId] }
        })
            .sort({ createdAt: 1 })
            .populate('sender', 'username')
            .populate({
                path: 'replyTo',
                populate: { path: 'sender', select: 'username' }
            })

        res.status(200).json(messages)
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})

export default roomRouter