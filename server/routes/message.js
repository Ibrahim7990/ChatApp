import express from 'express'
import auth_middleware from '../middleware/auth.js'
import Message from '../models/message.js'
import Room from '../models/room.js'

const messageRouter = express.Router()


messageRouter.delete('/:id', auth_middleware, async (req, res) => {
    try {
        const message = await Message.findById(req.params.id)
        if (!message) return res.status(404).json({ message: 'Message not found.' })

        // add userId to deletedFor array if not already there
        if (!message.deletedFor.includes(req.user.id)) {
            message.deletedFor.push(req.user.id)
            await message.save()
        }

        res.status(200).json({ message: 'Message deleted for you.' })
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})


messageRouter.delete('/:id/everyone', auth_middleware, async (req, res) => {
    try {
        const message = await Message.findById(req.params.id).populate('room')
        if (!message) return res.status(404).json({ message: 'Message not found.' })

        if (message.sender.toString() !== req.user.id) {
            return res.status(403).json({ message: 'You can only delete your own messages.' })
        }

        message.isDeleted = true
        message.content = ''
        message.fileUrl = undefined
        message.fileName = undefined
        message.fileSize = undefined
        await message.save()

        res.status(200).json({ messageId: message._id, roomId: message.room._id || message.room })
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})


messageRouter.patch('/:id', auth_middleware, async (req, res) => {
    try {
        const { content } = req.body
        if (!content?.trim()) return res.status(400).json({ message: 'Content is required.' })

        const message = await Message.findById(req.params.id)
        if (!message) return res.status(404).json({ message: 'Message not found.' })

        if (message.sender.toString() !== req.user.id) {
            return res.status(403).json({ message: 'You can only edit your own messages.' })
        }

        if (message.messageType !== 'text') {
            return res.status(400).json({ message: 'Only text messages can be edited.' })
        }

        message.content = content.trim()
        message.isEdited = true
        await message.save()

        res.status(200).json(message)
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})

export default messageRouter