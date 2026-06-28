import { useEffect, useState } from 'react';
import { listTasks } from './api';
import type { Task } from './types';

export default function App() {
  const [tasks, setTasks] = useState<Task[] | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    listTasks()
      .then(setTasks)
      .catch((e) => setError(String(e)));
  }, []);

  if (error) {
    return <div className="error">Error: {error}</div>;
  }
  if (tasks === null) {
    return <div className="loading">Loading…</div>;
  }
  if (tasks.length === 0) {
    return <div className="empty">No tasks yet</div>;
  }
  return (
    <div className="container">
      <h1>Tasks</h1>
      <ul>
        {tasks.map((t) => (
          <li key={t.id}>
            <span className={`status status-${t.status.toLowerCase()}`}>
              {t.status}
            </span>
            <span className="title">{t.title}</span>
          </li>
        ))}
      </ul>
    </div>
  );
}
