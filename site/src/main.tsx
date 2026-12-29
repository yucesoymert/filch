import { StrictMode } from 'react'
import { createRoot, hydrateRoot } from 'react-dom/client'
import App from './App.tsx'
import './index.css'

const root = document.getElementById('root')!, app = <StrictMode><App /></StrictMode>
if (root.firstChild) hydrateRoot(root, app) // the built page comes with its HTML (vite.config.ts)
else createRoot(root).render(app)
