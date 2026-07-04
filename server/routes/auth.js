import express from 'express';
import User from '../models/user.js';
import bcrypt from 'bcrypt';
import jwt from 'jsonwebtoken';
import auth_middleware from '../middleware/auth.js';

const authRouter = express.Router();

authRouter.post('/register', async (req, res) => {
    try {
        const { username, email, password } = req.body;
        if (!username || !email || !password) {
            return res.status(400).json({ message: 'Please fill in all fields.' });
        }

        const user_db = await User.findOne({ email });

        if (user_db) {
            return res.status(400).json({ message: 'User already exists.' });
        }

        const hashed_password = await bcrypt.hash(password, 10);

        const new_user = new User({
            username,
            email,
            password: hashed_password
        });

        await new_user.save();
        res.status(201).json({ message: 'User created successfully.' });
    } catch (error) {
        res.status(500).json({ message: 'Server error.' });
    }
});

authRouter.post('/login', async (req, res) => {
    try {
        const user_db = await User.findOne({ email: req.body.email });

        if (!user_db) {
            return res.status(400).json({ message: 'User does not exist.' });
        }

        const isMatch = await bcrypt.compare(req.body.password, user_db.password);

        if (!isMatch) {
            return res.status(400).json({ message: "Incorrect Password" });
        }

        const token = jwt.sign({ id: user_db._id }, process.env.JWT_SECRET, { expiresIn: '1h' });
        res.status(200).json({ message: 'Login successful.', token });

    } catch (error) {
        res.status(500).json({ message: 'Server error.' });
    }
})
authRouter.get('/status/:id', auth_middleware, async (req, res) => {
    try {
        const user = await User.findById(req.params.id).select('username isOnline lastSeen')
        if (!user) {
            return res.status(404).json({ message: 'User not found.' })
        }
        res.status(200).json({
            userId: user._id,
            username: user.username,
            isOnline: user.isOnline,
            lastSeen: user.lastSeen
        })
    } catch (error) {
        res.status(500).json({ message: 'Server error.' })
    }
})

export default authRouter;