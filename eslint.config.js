const lwcConfig = require('@salesforce/eslint-config-lwc');

module.exports = [
    ...lwcConfig.configs.recommended,
    {
        files: ['**/__tests__/**/*.js'],
        rules: {
            // getRecord.emit / getRecord.error is the Jest wire API, not a component wire.
            '@lwc/lwc/no-unexpected-wire-adapter-usages': 'off'
        }
    }
];
