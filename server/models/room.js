    import mongoose from 'mongoose';

    const roomSchema = new mongoose.Schema({
        name: {
            type: String,
            required: true,
            trim: true,
            maxlength: 60
        },
        description: {
            type: String,
            trim: true,
            maxlength: 200,
            default: ''
        },
        creator: {
            type: mongoose.Schema.Types.ObjectId,
            ref: 'User',
            required: true
        },
        members: [
            {
                type: mongoose.Schema.Types.ObjectId,
                ref: 'User'
            }
        ],
        isPrivate: {
            type: Boolean,
            default: false
        },
        lastActivity: {
            type: Date,
            default: Date.now
        },


    }, { timestamps: true });

    const Room = mongoose.model('Room', roomSchema);

    export default Room;