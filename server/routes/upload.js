import express from 'express'
import multer from 'multer'
import { CloudinaryStorage } from 'multer-storage-cloudinary'
import cloudinary from '../config/cloudinary.js'
import auth_middleware from '../middleware/auth.js'

const uploadRouter = express.Router()

const storage = new CloudinaryStorage({
    cloudinary,
    params: async (req, file) => {
        const isImage = file.mimetype.startsWith('image/')

        return {
            folder: 'chat_app',
            resource_type: isImage ? 'image' : 'raw',
            allowed_formats: [
                'jpg', 'jpeg', 'png', 'gif', 'webp',
                'pdf', 'doc', 'docx', 'xls', 'xlsx',
                'ppt', 'pptx', 'txt', 'csv', 'zip',
            ],
            // keep original filename so downloads make sense
            public_id: `${Date.now()}-${file.originalname.replace(/\s+/g, '_')}`,
        }
    },
})

const upload = multer({
    storage,
    limits: {
        fileSize: 10 * 1024 * 1024, // 10MB max
    },
})

// POST /api/upload
// POST /api/upload
uploadRouter.post('/', auth_middleware, (req, res, next) => {
    upload.single('file')(req, res, (err) => {
        if (err) {
            console.error('Multer error:', err.message, '| field:', err.field)
            return res.status(400).json({
                message: err.message,
                field: err.field
            })
        }
        next()
    })
}, async (req, res) => {
    try {
        if (!req.file) {
            return res.status(400).json({ message: 'No file uploaded.' })
        }

        return res.status(200).json({
            url: req.file.path,
            originalName: req.file.originalname,
            mimeType: req.file.mimetype,
            size: req.file.size,
            resourceType: req.file.mimetype.startsWith('image/') ? 'image' : 'file',
        })
    } catch (error) {
        console.error('Upload error:', error)
        res.status(500).json({ message: 'Upload failed.', error: error.message || String(error) })
    }
})
export default uploadRouter