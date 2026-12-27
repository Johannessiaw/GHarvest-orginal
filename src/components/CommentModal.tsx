import React, { useState } from 'react';
import { MessageCircle, Reply, Send, X } from 'lucide-react';
import type { CommentItem, CommunityPost } from '../types';
import { useStaff } from '../context/StaffContext';
import { useAuth } from '../context/AuthContext';

interface CommentModalProps {
  post: CommunityPost | null;
  onClose: () => void;
}

const CommentThread: React.FC<{
  comment: CommentItem;
  depth?: number;
  onReply: (comment: CommentItem) => void;
}> = ({ comment, depth = 0, onReply }) => (
  <div className={depth > 0 ? 'ml-6 border-l-2 border-[#DAE2DB] pl-3 dark:border-[#303734]' : ''}>
    <div className="rounded-2xl bg-[#F5F7F5] px-3.5 py-2.5 dark:bg-[#111A16]">
      <div className="flex items-center justify-between gap-2">
        <span className="text-xs font-bold text-[#10221B] dark:text-[#F3F5F4]">{comment.author}</span>
        <span className="text-[11px] text-[#52665A] dark:text-[#AEB7B2]">{comment.timestamp}</span>
      </div>
      <p className="mt-1 text-sm text-[#10221B] dark:text-[#F3F5F4]">{comment.text}</p>
      <button
        type="button"
        onClick={() => onReply(comment)}
        className="mt-1.5 inline-flex items-center gap-1 text-[11px] font-semibold text-[#194D3D] hover:underline dark:text-[#3AA775]"
      >
        <Reply className="h-3 w-3" />
        Reply
      </button>
    </div>
    {comment.replies.length > 0 && (
      <div className="mt-2 space-y-2">
        {comment.replies.map((reply) => (
          <CommentThread key={reply.id} comment={reply} depth={depth + 1} onReply={onReply} />
        ))}
      </div>
    )}
  </div>
);

export const CommentModal: React.FC<CommentModalProps> = ({ post, onClose }) => {
  const { posts, addComment } = useStaff();
  const { currentUser } = useAuth();
  const [text, setText] = useState('');
  const [replyingTo, setReplyingTo] = useState<CommentItem | null>(null);

  if (!post) return null;

  const livePost = posts.find((p) => p.id === post.id) || post;

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!text.trim()) return;
    addComment(livePost.id, currentUser?.name || 'Farmer', text.trim(), replyingTo?.id);
    setText('');
    setReplyingTo(null);
  };

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/50 p-0 sm:items-center sm:p-4">
      <div className="flex max-h-[85vh] w-full max-w-lg flex-col overflow-hidden rounded-t-3xl bg-white shadow-2xl dark:bg-[#171B19] sm:rounded-3xl">
        <div className="flex items-center justify-between border-b border-[#DAE2DB] px-5 py-3.5 dark:border-[#303734]">
          <div className="flex items-center gap-2">
            <MessageCircle className="h-5 w-5 text-[#194D3D] dark:text-[#3AA775]" />
            <h2 className="text-base font-bold text-[#10221B] dark:text-[#F3F5F4]">Comments</h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="rounded-xl p-1.5 text-[#52665A] hover:bg-[#F5F7F5] dark:text-[#AEB7B2] dark:hover:bg-[#303734]"
            aria-label="Close comments"
          >
            <X className="h-5 w-5" />
          </button>
        </div>

        <div className="flex-1 space-y-3 overflow-y-auto p-4">
          <div className="rounded-2xl border border-[#DAE2DB] p-3 text-xs text-[#52665A] dark:border-[#303734] dark:text-[#AEB7B2]">
            <span className="font-bold text-[#10221B] dark:text-[#F3F5F4]">{livePost.author}: </span>
            {livePost.body}
          </div>

          {livePost.comments.length === 0 ? (
            <p className="py-6 text-center text-sm text-[#52665A] dark:text-[#AEB7B2]">
              No comments yet. Start the discussion!
            </p>
          ) : (
            livePost.comments.map((comment) => (
              <CommentThread key={comment.id} comment={comment} onReply={setReplyingTo} />
            ))
          )}
        </div>

        <form
          onSubmit={handleSubmit}
          className="border-t border-[#DAE2DB] bg-white p-3 dark:border-[#303734] dark:bg-[#171B19]"
        >
          {replyingTo && (
            <div className="mb-2 flex items-center justify-between rounded-xl bg-[#194D3D]/10 px-3 py-1.5 text-xs text-[#194D3D] dark:bg-[#3AA775]/15 dark:text-[#3AA775]">
              <span>Replying to {replyingTo.author}</span>
              <button type="button" onClick={() => setReplyingTo(null)}>
                <X className="h-3.5 w-3.5" />
              </button>
            </div>
          )}
          <div className="flex items-center gap-2">
            <input
              type="text"
              value={text}
              onChange={(e) => setText(e.target.value)}
              placeholder={replyingTo ? 'Write a reply...' : 'Add a comment...'}
              className="flex-1 rounded-full border border-[#DAE2DB] bg-[#F5F7F5] px-4 py-2.5 text-sm text-[#10221B] outline-none focus:border-[#194D3D] dark:border-[#303734] dark:bg-[#111A16] dark:text-[#F3F5F4]"
            />
            <button
              type="submit"
              className="flex h-10 w-10 items-center justify-center rounded-full bg-[#194D3D] text-white hover:bg-[#0E3A2C] dark:bg-[#3AA775] dark:text-[#090B0A]"
              aria-label="Send comment"
            >
              <Send className="h-4 w-4" />
            </button>
          </div>
        </form>
      </div>
    </div>
  );
};
