# Steam Deals Tracker 
------------------------------------------------

# Descripton
A Flutter-based mobile application for monitoring Steam game promotions and discounts in real-time, tracking historical pricing (All-Time Low), filtering games based on specific needs or preferences, and managing user preferences and wishlists. The application using CheapShark API to retrieve real-time discount offer data for PC/Steam games

# Limitation :
1. Indonesian Rupiah (IDR) currency conversion still relies on manually set values/rules and does not yet support real-time currency conversion for various countries via an exchange rate API.
2. Grouping or recommendations based on game categories depend on the category/genre field structure or the mapping available within the game data.
3. The notification feature (notification_screen.dart) currently functions primarily while the app is active or based on loaded data; it does not yet support background push notifications.
4. The primary focus is on tracking offers/prices related to Steam and the stores connected to the data sources; it does not yet encompass the full spectrum of PC or console storefronts.
5. The login system, category preferences, and wishlist rely on local storage on the device; consequently, data is not synchronized across devices or accounts via a cloud server, and the system does not yet utilize production-grade backend authentication.
6. Promotional data and price history depend on availability as well as the limitations or response formats of third-party services (CheapShark / Steam Store) and local data (games.json); consequently, data completeness may be restricted in the event of connection issues or changes to API responses.
