import type { Config } from 'tailwindcss';

/**
 * Colours map to CSS variables defined in globals.css, which carry the Sheasy
 * design tokens (packages/design-tokens). Light is the default; dark is applied
 * via prefers-color-scheme (D-50). Never hard-code colours in components.
 */
const config: Config = {
  content: ['./src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        screen: 'var(--bg-screen)',
        surface: 'var(--bg-surface)',
        'surface-raised': 'var(--bg-surfaceRaised)',
        'accent-subtle': 'var(--bg-accentSubtle)',
        overlay: 'var(--bg-overlay)',
        'border-default': 'var(--border-default)',
        'border-strong': 'var(--border-strong)',
        'border-focus': 'var(--border-focus)',
        primary: 'var(--text-primary)',
        secondary: 'var(--text-secondary)',
        tertiary: 'var(--text-tertiary)',
        'on-accent': 'var(--text-onAccent)',
        accent: 'var(--text-accent)',
        'accent-fill': 'var(--accent-fill)',
        'accent-fill-pressed': 'var(--accent-fillPressed)',
        success: 'var(--status-success)',
        'success-subtle': 'var(--status-successSubtle)',
        warning: 'var(--status-warning)',
        'warning-subtle': 'var(--status-warningSubtle)',
        error: 'var(--status-error)',
        'error-subtle': 'var(--status-errorSubtle)',
        info: 'var(--status-info)',
        'info-subtle': 'var(--status-infoSubtle)',
      },
      borderRadius: {
        sm: '8px',
        md: '12px',
        lg: '16px',
        xl: '20px',
        '2xl': '24px',
        full: '999px',
      },
      boxShadow: {
        card: 'var(--shadow-card)',
        'card-raised': 'var(--shadow-cardRaised)',
        elevated: 'var(--shadow-elevated)',
      },
      fontFamily: {
        sans: ['var(--font-inter)', 'system-ui', 'sans-serif'],
        wordmark: ['var(--font-bricolage)', 'var(--font-inter)', 'sans-serif'],
      },
      backgroundImage: {
        'brand-gradient': 'linear-gradient(135deg, #1A56DB 0%, #3B82F6 100%)',
      },
      minHeight: {
        touch: '44px',
      },
      minWidth: {
        touch: '44px',
      },
    },
  },
  plugins: [],
};

export default config;
